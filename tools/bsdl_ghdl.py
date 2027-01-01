"""Optional VHDL-2008 expression evaluation for trusted local BSDL entities.

Example: python tools/bsdl_ghdl.py chip.bsd --work /external/new-dir --package support.vhd
The input and support packages are VHDL programs. Only use trusted inputs.
"""
import argparse
import json
import re
import subprocess
from pathlib import Path
from bsdl import pad_bank, parse, tap_map, usercode_setup

def extract(source, work, packages, generics):
    text = source.read_text(encoding="utf8")
    clean = re.sub(r"--[^\n]*", "", text)
    entity = re.search(r"\bentity\s+(\w+)\s+is\b", clean, re.I)
    if not entity:
        raise ValueError("Missing entity")
    name = entity[1]
    keys = re.findall(r"attribute\s+(\w+)\s+of\s+" + re.escape(name) +
                      r"\s*:\s*entity\s+is\b", clean, re.I)
    report = []
    for key in keys:
        k = key.upper()
        if k in {"INSTRUCTION_LENGTH", "BOUNDARY_LENGTH"}:
            expr = f"integer'image({name}'{key})"
        elif k in {"INSTRUCTION_OPCODE","BOUNDARY_REGISTER","INSTRUCTION_CAPTURE",
                   "INSTRUCTION_DISABLE","INSTRUCTION_GUARD","INSTRUCTION_PRIVATE",
                   "IDCODE_REGISTER","USERCODE_REGISTER","REGISTER_ACCESS","PIN_MAP",
                   "COMPLIANCE_PATTERNS"}:
            expr = f"{name}'{key}"
        else:
            continue
        report.append(f'    report "VIP_{k}=" & {expr} severity note;')
    work.mkdir(parents=True, exist_ok=False)
    arch = work / "read_attrs.vhd"
    arch.write_text(f"architecture vip_attrs of {name} is\nbegin\n  process begin\n" +
                    "\n".join(report) + "\n    wait;\n  end process;\nend architecture;\n",
                    encoding="utf8")
    def ghdl(*args):
        res = subprocess.run(["ghdl", *args], cwd=work, text=True,
                             stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=60)
        if res.returncode:
            raise RuntimeError(res.stdout)
        return res.stdout
    opts = ["--std=08", "-frelaxed-rules"]
    for src in [*packages, source, arch]:
        ghdl("-a", *opts, str(src.resolve()))
    ghdl("-e", *opts, name, "vip_attrs")
    log = ghdl("-r", *opts, name, "vip_attrs", *["-g"+g for g in generics], "--stop-time=0ns")
    values = re.findall(r"VIP_(\w+)=(.*)", log)
    rendered = f"entity {name} is\n" + "".join(
        f'attribute {k} of {name} : entity is "{v}";\n' for k,v in values)
    return parse(rendered)

if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("source", type=Path)
    parser.add_argument("--work", required=True, type=Path)
    parser.add_argument("--package", action="append", default=[], type=Path)
    parser.add_argument("--generic", action="append", default=[])
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--sv", action="store_true")
    mode.add_argument("--tap-map", action="store_true")
    mode.add_argument("--usercode-sv", action="store_true")
    parser.add_argument("--preserve-x", action="store_true")
    args = parser.parse_args()
    entity=extract(args.source, args.work.resolve(), args.package, args.generic)
    unknown = "x" if args.preserve_x else "0"
    if args.tap_map:
        print(tap_map(entity, unknown))
    elif args.usercode_sv:
        print(usercode_setup(entity))
    elif args.sv:
        print(pad_bank(entity, unknown))
    else:
        print(json.dumps(entity, indent=2))
