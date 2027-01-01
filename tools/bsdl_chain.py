# SPDX-License-Identifier: Apache-2.0
"""Translate a TDO-first JSON list of BSDL devices into a scan_chain call."""
import argparse
import json
import re
from pathlib import Path

from bsdl import parse


def opcode_patterns(tap, name):
    width = tap["ir_bits"]
    patterns = tap["opcodes"].get(name, [])
    if not patterns:
        raise ValueError(f"Missing opcode for {name}")
    if any(len(p) != width or not re.fullmatch("[01xX]+", p) for p in patterns):
        raise ValueError(f"Invalid {name} opcode pattern")
    return patterns


def resolve_opcode(tap, name, override, *, allow_bypass=False):
    patterns = opcode_patterns(tap, name)
    if override is None:
        if len(patterns) != 1 or not re.fullmatch("[01]+", patterns[0]):
            raise ValueError(f"Specify a concrete opcode for {name}")
        override = patterns[0]
    if not isinstance(override, str) or not re.fullmatch("[01]+", override):
        raise ValueError("Opcode must be a binary string")
    if not any(re.fullmatch(p.upper().replace("X", "[01]"), override) for p in patterns):
        raise ValueError(f"Opcode does not match {name}")
    if "0" not in override and not allow_bypass:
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


STANDARD_REGISTERS = {
    "BYPASS": "BYPASS", "CLAMP": "BYPASS", "HIGHZ": "BYPASS",
    "IDCODE": "DEVICE_ID", "USERCODE": "DEVICE_ID",
    "EXTEST": "BOUNDARY", "INTEST": "BOUNDARY", "SAMPLE": "BOUNDARY",
    "PRELOAD": "BOUNDARY", "SAMPLE_PRELOAD": "BOUNDARY",
}


def register_for_instruction(tap, name, registers):
    declared = registers.get(name, (None, None))
    standard = STANDARD_REGISTERS.get(name)
    if standard is None:
        return declared
    if standard == "BOUNDARY":
        size = int(tap["attributes"]["BOUNDARY_LENGTH"])
    else:
        size = 1 if standard == "BYPASS" else 32
    if not 1 <= size <= 0x7fffffff:
        raise ValueError(f"Invalid DR width for {name}")
    if declared[0] is not None and declared != (standard, size):
        raise ValueError(f"REGISTER_ACCESS conflicts with {name}")
    return standard, size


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
            register, size = register_for_instruction(tap, name, registers)
            if size is None:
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


def configure_paths(entries, base):
    """Return reset paths and concrete public opcode mappings in TAP order."""
    if not isinstance(entries, list) or not entries:
        raise ValueError("Provide a nonempty TAP list")
    profiles = []
    for index, entry in enumerate(entries):
        try:
            tap = parse((base / entry["bsdl"]).read_text(encoding="utf8"))
            width = tap["ir_bits"]
            if not 2 <= width <= 0x7fffffff:
                raise ValueError("Invalid IR width")
            registers = scan_registers(tap)
            private = set(re.findall(r"\w+", tap["attributes"].get("INSTRUCTION_PRIVATE", "").upper()))
            override = entry.get("opcodes", {})
            if not isinstance(override, dict):
                raise ValueError("opcodes must be an object keyed by instruction name")
            override = {name.upper(): value for name, value in override.items()}
            extra = (override.keys() - tap["opcodes"].keys()) | (override.keys() & private)
            if extra:
                raise ValueError(f"Unknown or private opcode override: {', '.join(sorted(extra))}")
            has_idcode = "IDCODE" in tap["opcodes"]
            if has_idcode:
                reset = resolve_opcode(tap, "IDCODE", entry.get("reset_opcode"))
            elif "reset_opcode" in entry:
                raise ValueError("reset_opcode requires an IDCODE instruction")
            else:
                reset = None

            paths = {}
            if reset is not None:
                paths[reset] = 32
            local = set(paths)
            custom = {}
            for name in tap["opcodes"]:
                if name in private:
                    continue
                _, size = register_for_instruction(tap, name, registers)
                if size is None:
                    if name in override:
                        raise ValueError(f"No REGISTER_ACCESS width for {name}")
                    continue
                selected = override.get(name, [])
                if isinstance(selected, str):
                    selected = [selected]
                if not isinstance(selected, list) or any(not isinstance(op, str) for op in selected):
                    raise ValueError(f"Invalid opcode list for {name}")
                patterns = opcode_patterns(tap, name)
                concrete = [pat for pat in patterns if re.fullmatch("[01]+", pat)]
                if name == "IDCODE":
                    selected = [*selected, reset]
                if any(re.search("[xX]", pat) for pat in patterns) and not selected:
                    raise ValueError(f"Supply concrete opcodes for {name}")
                for candidate in dict.fromkeys([*concrete, *selected]):
                    opcode = resolve_opcode(tap, name, candidate, allow_bypass=name == "BYPASS")
                    if opcode in paths and paths[opcode] != size:
                        raise ValueError(f"Conflicting DR widths for opcode {opcode}")
                    paths[opcode] = size
                    if name in STANDARD_REGISTERS:
                        local.add(opcode)
                    else:
                        custom[opcode] = size
            profiles.append((width, reset, paths, {op: n for op, n in custom.items() if op not in local}))
        except (OSError, ValueError, KeyError, TypeError, AttributeError) as exc:
            raise ValueError(f"TAP {index} near TDO first, {exc}") from exc
    if sum(width for width, *_ in profiles) > 0x7fffffff:
        raise ValueError("Chain exceeds the queue index range")
    return profiles


def sv_opcode(opcode):
    if opcode is None:
        return "{}"
    words = [f"32'h{int(opcode[max(0, end - 32):end], 2):08x}"
             for end in range(len(opcode), 0, -32)]
    return "'{" + ", ".join(words) + "}"


def emit_passive(profiles):
    lines = ["function automatic void configure_bsdl_paths(jtag_vip_pkg::jtag_cfg cfg);",
             '  if (cfg == null) $fatal(1, "Missing JTAG configuration");',
             '  if (cfg.chain.size() != 0) $fatal(1, "Expected an empty JTAG chain");']
    for index, (width, reset, paths, _) in enumerate(profiles):
        reset_dr = 1 if reset is None else 32
        lines += [f"  if (!cfg.add_tap({width}, {sv_opcode(reset)}, {reset_dr}))",
                  f'    $fatal(1, "Invalid BSDL reset path for TAP {index}");']
        for opcode, size in paths.items():
            if opcode == reset or "0" not in opcode:
                continue
            lines += [f"  if (!cfg.map_dr({index}, {sv_opcode(opcode)}, {size}))",
                      f'    $fatal(1, "Invalid BSDL DR path for TAP {index}");']
    return "\n".join([*lines, "endfunction"])


def emit_responder(profiles):
    if len(profiles) != 1:
        raise ValueError("Responder configuration takes exactly one TAP")
    width, reset, _, custom = profiles[0]
    lines = ["// Insert before serve(), after configuring the TAP's standard instructions.",
             "begin"]
    if reset is not None:
        lines.append("  logic [31:0] bsdl_reset_ir[$];")
    lines.append(f'  if (tap.ir_bits != {width}) $fatal(1, "BSDL IR width mismatch");')
    if reset is None:
        lines.append('  if (tap.has_idcode) $fatal(1, "Expected BYPASS as reset instruction");')
    else:
        lines += [f"  bsdl_reset_ir = {sv_opcode(reset)};",
                  "  if (!tap.has_idcode || tap.reset_ir() !== bsdl_reset_ir)",
                  '    $fatal(1, "BSDL IDCODE reset instruction mismatch");']
    for opcode, size in custom.items():
        lines += [f"  if (!tap.define_dr({sv_opcode(opcode)}, {size}))",
                  '    $fatal(1, "Invalid BSDL custom DR path");']
    return "\n".join([*lines, "end"])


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
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--sv", action="store_true")
    mode.add_argument("--passive-sv", action="store_true")
    mode.add_argument("--responder-sv", action="store_true")
    args = parser.parse_args()
    entries = json.loads(args.manifest.read_text(encoding="utf8"))
    if args.passive_sv or args.responder_sv:
        profiles = configure_paths(entries, args.manifest.parent)
        print(emit_passive(profiles) if args.passive_sv else emit_responder(profiles))
    else:
        plan = assemble(entries, args.manifest.parent)
        print(emit(plan) if args.sv else json.dumps(plan, indent=2))
