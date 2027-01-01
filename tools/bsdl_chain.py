# SPDX-License-Identifier: Apache-2.0
"""Translate a TDO-first JSON list of BSDL devices into a scan_chain call."""
import argparse
import json
import re
from pathlib import Path

from bsdl import parse


def resolve_opcode(tap, name, override):
    width = tap["ir_bits"]
    patterns = tap["opcodes"].get(name, [])
    if not patterns:
        raise ValueError(f"Missing opcode for {name}")
    if any(len(p) != width or not re.fullmatch("[01xX]+", p) for p in patterns):
        raise ValueError(f"Invalid {name} opcode pattern")
    if override is None:
        if len(patterns) != 1 or not re.fullmatch("[01]+", patterns[0]):
            raise ValueError(f"Specify a concrete opcode for {name}")
        override = patterns[0]
    if not isinstance(override, str) or not re.fullmatch("[01]+", override):
        raise ValueError("Opcode must be a binary string")
    if not any(re.fullmatch(p.upper().replace("X", "[01]"), override) for p in patterns):
        raise ValueError(f"Opcode does not match {name}")
    if "0" not in override:
        raise ValueError("All ones selects BYPASS")
    return override


def assemble(entries, base):
    if not isinstance(entries, list) or not entries:
        raise ValueError("Provide a nonempty TAP list")
    plan = dict(ir_widths=[], dr_widths=[], instructions=[], payload=[])
    for index, entry in enumerate(entries):
        try:
            tap = parse((base / entry["bsdl"]).read_text(encoding="utf8"))
            width = tap["ir_bits"]
            if not 2 <= width <= 0x7fffffff:
                raise ValueError("Invalid IR width")
            plan["ir_widths"].append(width)
            name = entry["instruction"].upper()
            if name == "BYPASS":
                if any(k in entry for k in ("data", "opcode", "dr_bits")):
                    raise ValueError("BYPASS takes no arguments")
                plan["dr_widths"].append(0)
                continue
            opcode = resolve_opcode(tap, name, entry.get("opcode"))
            if name in {"IDCODE", "USERCODE"}:
                size = 32
            elif name in {"EXTEST", "SAMPLE", "PRELOAD", "SAMPLE_PRELOAD"}:
                size = int(tap["attributes"]["BOUNDARY_LENGTH"])
            else:
                size = entry["dr_bits"]
            if type(size) is not int or not 1 <= size <= 0x7fffffff:
                raise ValueError("Invalid DR width")
            if entry.get("dr_bits", size) != size:
                raise ValueError("DR width mismatch")
            data = entry.get("data", "0" * 32 if name in {"IDCODE", "USERCODE"} else None)
            if not isinstance(data, str) or len(data) != size or not re.fullmatch("[01]+", data):
                raise ValueError(f"Supply {size} binary data digits")
            plan["dr_widths"].append(size)
            plan["instructions"].extend(map(int, reversed(opcode)))
            plan["payload"].extend(map(int, reversed(data)))
        except (OSError, ValueError, KeyError, TypeError, AttributeError) as exc:
            raise ValueError(f"TAP {index} near TDO first, {exc}") from exc
    if max(sum(plan["ir_widths"]), sum(n or 1 for n in plan["dr_widths"])) > 0x7fffffff:
        raise ValueError("Chain exceeds the queue index range")
    return plan


def emit(plan):
    lines = ["task automatic scan_bsdl(virtual jtag_if bus, output logic ir_rx[$],",
             "                         output logic dr_rx[$], output int unsigned status);",
             "  int unsigned ir_widths[$], dr_widths[$];",
             "  bit instructions[$], payload[$];"]
    for key, values in plan.items():
        for value in values:
            lines.append(f"  {key}.push_back({value});")
    lines += ["  bus.scan_chain(ir_widths,dr_widths,instructions,payload,0,0,1,ir_rx,dr_rx,status);",
              "endtask"]
    return "\n".join(lines)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("manifest", type=Path)
    parser.add_argument("--sv", action="store_true")
    args = parser.parse_args()
    plan = assemble(json.loads(args.manifest.read_text(encoding="utf8")), args.manifest.parent)
    print(emit(plan) if args.sv else json.dumps(plan, indent=2))
