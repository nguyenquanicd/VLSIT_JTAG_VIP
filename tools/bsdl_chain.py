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


def scan_registers(tap):
    """Resolve the REGISTER_ACCESS instruction associations for scan planning."""
    attributes = tap["attributes"]
    access = attributes.get("REGISTER_ACCESS", "").strip().upper()
    if not access:
        return {}

    widths = {"BYPASS": 1, "DEVICE_ID": 32, "BOUNDARY": None}
    instructions = {}
    association = re.compile(r"\s*([A-Z]\w*)\s*(?:\[\s*(\d+)\s*\])?\s*\(([^()]+)\)\s*(,|$)")
    offset = 0
    while offset < len(access):
        match = association.match(access, offset)
        if not match or (match[4] == "," and match.end() == len(access)):
            raise ValueError("Invalid BSDL REGISTER_ACCESS association")
        register, length, names, _ = match.groups()
        size = int(length) if length is not None else widths.get(register)
        if register == "BOUNDARY":
            size = int(attributes["BOUNDARY_LENGTH"])
        if size is None or not 1 <= size <= 0x7fffffff:
            raise ValueError(f"Invalid REGISTER_ACCESS width for {register}")
        if register != "BOUNDARY" and register in widths and widths[register] != size:
            raise ValueError(f"Conflicting REGISTER_ACCESS widths for {register}")
        if register == "BOUNDARY" and length is not None and int(length) != size:
            raise ValueError("REGISTER_ACCESS conflicts with BOUNDARY_LENGTH")
        widths[register] = size
        for description in names.split(","):
            instruction = re.fullmatch(
                r"\s*([A-Z]\w*)(?:\s+CAPTURES\s+([01X]+))?\s*", description
            )
            if not instruction:
                raise ValueError(f"Invalid REGISTER_ACCESS instruction {description.strip()}")
            name, capture = instruction.groups()
            if name in instructions:
                raise ValueError(f"Duplicate REGISTER_ACCESS instruction {name}")
            if capture is not None and len(capture) != size:
                raise ValueError(f"REGISTER_ACCESS capture width mismatch for {name}")
            instructions[name] = (register, size)
        offset = match.end()
    return instructions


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
            registers = scan_registers(tap)
            if name == "BYPASS":
                if registers.get(name, ("BYPASS", 1)) != ("BYPASS", 1):
                    raise ValueError("REGISTER_ACCESS conflicts with BYPASS")
                if any(k in entry for k in ("data", "opcode", "dr_bits")):
                    raise ValueError("BYPASS takes no arguments")
                plan["dr_widths"].append(0)
                continue
            opcode = resolve_opcode(tap, name, entry.get("opcode"))
            register, size = registers.get(name, (None, None))
            mandatory = None
            if name in {"IDCODE", "USERCODE"}:
                mandatory = ("DEVICE_ID", 32)
            elif name in {"EXTEST", "INTEST", "SAMPLE", "PRELOAD", "SAMPLE_PRELOAD"}:
                mandatory = ("BOUNDARY", int(tap["attributes"]["BOUNDARY_LENGTH"]))
            elif name in {"CLAMP", "HIGHZ"}:
                mandatory = ("BYPASS", 1)
            if mandatory is not None:
                if register is not None and (register, size) != mandatory:
                    raise ValueError(f"REGISTER_ACCESS conflicts with {name}")
                register, size = mandatory
            elif size is None:
                size = entry.get("dr_bits")
                if size is None:
                    raise ValueError(f"Provide dr_bits or REGISTER_ACCESS for {name}")
            if type(size) is not int or not 1 <= size <= 0x7fffffff:
                raise ValueError("Invalid DR width")
            configured_width = entry.get("dr_bits", size)
            if type(configured_width) is not int or configured_width != size:
                raise ValueError("DR width mismatch")
            default_data = "0" * size if register in {"BYPASS", "DEVICE_ID"} else None
            data = entry.get("data", default_data)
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
