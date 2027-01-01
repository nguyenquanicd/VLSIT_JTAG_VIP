"""Extract common TAP attributes from one BSDL entity."""
import argparse
import json
import re
from pathlib import Path
def expand(value, constants, stack=()):
    parts=[]
    for part in re.findall(r'"(?:[^"]|"")*"|[^&"]+',value):
        key=part.strip().upper()
        if not key:
            continue
        if key in stack:
            raise ValueError("Circular BSDL constant "+key)
        if key in constants:
            parts.append(expand(constants[key],constants,stack+(key,)))
        elif key.startswith('"'):
            parts.append(part[1:-1].replace('""','"'))
        else:
            parts.append(part.strip())
    return "".join(parts)


CONTROLLED_OUTPUTS = {"OUTPUT2", "OUTPUT3", "BIDIR", "BIDIR_OUT"}


def pad_bank(result, unknown="0"):
    """Emit a boundary shift register with parallel pins ordered by first cell."""
    cells={int(k):v for k,v in result["cells"].items()}
    count=int(result["attributes"].get("BOUNDARY_LENGTH",len(cells)))
    if not count or set(cells)!=set(range(count)):
        raise ValueError("Missing or noncontiguous boundary cells")
    pins=list(dict.fromkeys(v[1].upper() for _,v in sorted(cells.items()) if v[1]!="*"))
    if not pins:
        raise ValueError("No parallel pins")
    n = len(pins)
    compliance = result.get("compliance")
    compliance_ports, compliance_logic, comments = [], [], []
    if compliance:
        width = len(compliance["ports"])
        terms = []
        for pattern in compliance["patterns"]:
            mask = "".join("0" if bit == "X" else "1" for bit in pattern)
            value = pattern.replace("X", "0")
            terms.append(f"((compliance_sample & {width}'b{mask}) === {width}'b{value})")
        compliance_ports = [f" input logic [{width-1}:0] compliance_sample,"]
        compliance_logic = [" wire compliance_active=" + " || ".join(terms) + ";"]
        comments = ["// Compliance pin order, MSB first: " + ", ".join(compliance["ports"])]
    boundary_drive = "extest && compliance_active" if compliance else "extest"
    clock_reset = "bank_rst_n" if compliance else "trst_n"
    lines = comments + [
        "module bsdl_pad_bank(input logic tck,trst_n,cap,shift,update,extest,tdi,",
        *compliance_ports,
        f" input logic [{n-1}:0] pad_in,core_out,core_oe,",
        f" output logic [{n-1}:0] pad_out,pad_oe,core_in,output wire tdo);",
        f" logic [{count-1}:0] sr,latched,sample;",
        *compliance_logic,
    ]
    if compliance:
        lines += [" wire bank_rst_n=trst_n && compliance_active;",
                  " assign tdo=compliance_active?sr[0]:1'bz;"]
    else:
        lines.append(" assign tdo=sr[0];")
    lines += [" always_comb begin",
              "   pad_out=core_out; pad_oe=core_oe; core_in=pad_in; sample='0;"]
    if unknown not in ("0","1","x"):
        raise ValueError("Unknown reset policy")
    safe=[unknown]*count
    controls={}
    for i,fields in cells.items():
        if fields[2].upper() in CONTROLLED_OUTPUTS and len(fields) > 4:
            control,disable=int(fields[4]),int(fields[5])
            if control in controls and controls[control]!=disable:
                raise ValueError("Inconsistent shared disable polarity")
            controls[control]=disable
    for i,(cell,name,kind,reset,*opts) in sorted(cells.items()):
        kind=kind.upper()
        if reset in ("0","1"):
            safe[count-1-i]=reset
        elif i in controls:
            safe[count-1-i]=str(controls[i])
        if kind in ("CONTROL","CONTROLR","INTERNAL"):
            if kind!="INTERNAL": continue
            lines.append(f"   sample[{i}]=latched[{i}];")
            continue
        j=pins.index(name.upper())
        lines.append(f"   // pin {j} = {name}")
        if kind in ("INPUT", "OBSERVE_ONLY", "CLOCK", "BIDIR_IN", "BIDIR"):
            lines.append(f"   sample[{i}]=pad_in[{j}];")
            if kind in ("INPUT", "BIDIR_IN", "BIDIR"):
                lines.append(f"   if({boundary_drive}) core_in[{j}]=latched[{i}];")
        if kind in CONTROLLED_OUTPUTS:
            if kind!="BIDIR":
                lines.append(f"   sample[{i}]=core_out[{j}];")
            enable="1'b1"
            if kind != "OUTPUT2" or opts:
                ctl,disable_value=int(opts[0]),int(opts[1])
                if cells[ctl][2].upper() not in ("CONTROL","CONTROLR") or disable_value not in (0,1):
                    raise ValueError("Invalid control cell")
                enable=f"(latched[{ctl}]!=1'b{disable_value})"
                lines.append(f"   sample[{ctl}]=core_oe[{j}] ^ 1'b{disable_value};")
            value=f"latched[{i}]"
            if len(opts) == 3 and opts[2] in ("0", "1"):
                value=f"({enable}?latched[{i}]:1'b{opts[2]})"
                enable="1'b1"
            lines.append(f"   if({boundary_drive}) begin pad_out[{j}]={value}; pad_oe[{j}]={enable}; end")
        elif kind not in ("INPUT", "OBSERVE_ONLY", "CLOCK", "BIDIR_IN"):
            raise ValueError("Unsupported boundary function "+kind)
    lines+=[" end",f" always_ff @(posedge tck or negedge {clock_reset})",
            "   if(!trst_n) sr<='0; else if(cap) sr<=sample;",
            f"   else if(shift) sr<=(sr>>1) | ({count}'(tdi)<<{count-1});",
            f" always_ff @(negedge tck or negedge {clock_reset})",
            f"   if(!trst_n) latched<={count}'b{''.join(safe)}; else if(update) latched<=sr;",
            "endmodule"]
    # Optional resolved wrapper, with weak drive only when the associated
    # boundary output is disabled. External drivers use the same tri nets.
    lines += [f"module bsdl_board #(parameter logic [{n-1}:0] PULL_UP='0, PULL_DOWN='0)(",
              " input logic tck,trst_n,cap,shift,update,extest,tdi,",
              *compliance_ports,
              f" input logic [{n-1}:0] core_out,core_oe,",
              f" inout tri [{n-1}:0] pads, output wire [{n-1}:0] core_in,output wire tdo);",
              f" wire [{n-1}:0] pad_out,pad_oe;",
              *compliance_logic,
              " bsdl_pad_bank bank(.pad_in(pads),.*);",
              f" for(genvar j=0;j<{n};j++) begin : resolve_pad",
              "   assign pads[j]=pad_oe[j]?pad_out[j]:1'bz;",
              "   assign (weak1,weak0) pads[j]=PULL_UP[j]?1'b1:1'bz;",
              "   assign (weak1,weak0) pads[j]=PULL_DOWN[j]?1'b0:1'bz;",
              " end"]
    for index, (_,name,kind,_,*opts) in sorted(cells.items()):
        if kind.upper() in CONTROLLED_OUTPUTS and len(opts) == 3:
            result = opts[2].upper()
            value={"PULL0":"0","PULL1":"1","WEAK0":"0","WEAK1":"1"}.get(result)
            if result == "KEEPER":
                pin = pins.index(name.upper())
                lines.extend([
                    f" logic keeper_last_{index}=1'bz;",
                    f" always @(pads[{pin}] or trst_n) begin",
                    f"   if(trst_n!==1'b1) keeper_last_{index}<=1'bz;",
                    f"   else if(pads[{pin}]===1'b0 || pads[{pin}]===1'b1) keeper_last_{index}<=pads[{pin}];",
                    " end",
                    f" assign (weak1,weak0) pads[{pin}]=(trst_n===1'b1 && {boundary_drive} && !pad_oe[{pin}])?keeper_last_{index}:1'bz;",
                ])
            elif value is not None:
                pin=pins.index(name.upper())
                lines.append(f" assign (weak1,weak0) pads[{pin}]=({boundary_drive} && !pad_oe[{pin}])?1'b{value}:1'bz;")
    lines.append("endmodule")
    return "\n".join(lines)


def tap_map(result, unknown="0"):
    """Emit queues for jtag_responder_if.configure_boundary_map()."""
    cells = {int(index): fields for index, fields in result["cells"].items()}
    count = int(result["attributes"].get("BOUNDARY_LENGTH", len(cells)))
    if count <= 0 or set(cells) != set(range(count)):
        raise ValueError("Missing or noncontiguous boundary cells")
    if unknown not in {"0", "1", "x"}:
        raise ValueError("Invalid unknown safe-bit policy")
    pins = list(dict.fromkeys(fields[1].upper() for _, fields in sorted(cells.items())
                              if fields[1] != "*"))
    if not pins:
        raise ValueError("No parallel pins")
    pin_index = {name: index for index, name in enumerate(pins)}
    capture = [("CAP_UNKNOWN", -1, "0")] * count
    reset = [unknown] * count
    pads = [(-1, -1, "0", "DISABLE_Z")] * len(pins)
    control_pads = {}
    disabled_modes = {
        "Z": "DISABLE_Z", "0": "DISABLE_ZERO", "1": "DISABLE_ONE",
        "PULL0": "DISABLE_WEAK_ZERO", "WEAK0": "DISABLE_WEAK_ZERO",
        "PULL1": "DISABLE_WEAK_ONE", "WEAK1": "DISABLE_WEAK_ONE",
        "KEEPER": "DISABLE_KEEPER",
    }

    for index, (_, name, function, safe, *options) in sorted(cells.items()):
        function = function.upper()
        if safe.upper() not in {"0", "1", "X"}:
            raise ValueError(f"Invalid safe bit for cell {index}")
        if safe in {"0", "1"}:
            reset[index] = safe
        if function in {"CONTROL", "CONTROLR", "INTERNAL"}:
            capture[index] = ("CAP_UPDATE", -1, "0")
            continue
        pad = pin_index.get(name.upper())
        if pad is None:
            raise ValueError(f"Cell {index} requires a named pin")
        if function in {"INPUT", "OBSERVE_ONLY", "CLOCK", "BIDIR_IN", "BIDIR"}:
            capture[index] = ("CAP_PIN", pad, "0")
        elif function in {"OUTPUT2", "OUTPUT3", "BIDIR_OUT"}:
            capture[index] = ("CAP_CORE", pad, "0")
        else:
            raise ValueError(f"Unsupported boundary function {function} in cell {index}")

        if function not in {"OUTPUT2", "OUTPUT3", "BIDIR", "BIDIR_OUT"}:
            continue
        if pads[pad][0] >= 0:
            raise ValueError(f"Multiple output cells for {name}")
        if function == "OUTPUT2" and not options:
            pads[pad] = (index, -1, "0", "DISABLE_Z")
            continue
        if len(options) != 3:
            raise ValueError(f"Missing or invalid control descriptor for cell {index}")
        control = int(options[0])
        polarity, disable = options[1], disabled_modes.get(options[2].upper())
        if (control not in cells or cells[control][2].upper() not in {"CONTROL", "CONTROLR"}
                or polarity not in {"0", "1"} or disable is None):
            raise ValueError(f"Invalid control cell or disable result for cell {index}")
        pads[pad] = (index, control, polarity, disable)
        control_pads.setdefault(control, []).append((pad, polarity))

    for control, users in control_pads.items():
        pad, polarity = users[0]
        capture[control] = ("CAP_ENABLE", pad, polarity)
        polarities = {polarity for _, polarity in users}
        if cells[control][3].upper() == "X" and len(polarities) == 1:
            reset[control] = next(iter(polarities))

    def queue(items):
        return "'{" + ", ".join(items) + "}"

    capture_items = (f"'{{{source}, {pad}, 1'b{invert}}}"
                     for source, pad, invert in capture)
    pad_items = (f"'{{{value}, {control}, 1'b{polarity}, {mode}}}"
                 for value, control, polarity, mode in pads)
    lines = ["// Pad index order"] + [f"// {i}: {pin}" for i, pin in enumerate(pins)]
    lines += ["// Import jtag_responder_pkg::* and replace tap with the responder instance.",
              "if (!tap.configure_boundary_map(",
              "    " + queue(capture_items) + ",",
              "    " + queue(pad_items) + ",",
              "    " + queue("1'b" + bit for bit in reset) + "))",
              '  $fatal(1, "Invalid BSDL boundary layout");']
    compliance = result.get("compliance")
    if compliance:
        width = len(compliance["ports"])
        lines.append(f"// Set COMPLIANCE_PINS={width}. Connect compliance_sample MSB first.")
        lines.append("// Compliance pin order: " + ", ".join(compliance["ports"]))
        patterns = queue(f"{width}'b{pattern.lower()}" for pattern in compliance["patterns"])
        lines.append(f"if (!tap.configure_compliance({patterns}))")
        lines.append('  $fatal(1, "Invalid BSDL compliance pattern");')
    return "\n".join(lines)


def usercode_setup(result):
    """Emit a read-only USERCODE configuration from literal BSDL fields."""
    signature = result["attributes"].get("USERCODE_REGISTER", "").upper()
    if not re.fullmatch("[01X]{32}", signature):
        raise ValueError("USERCODE_REGISTER must have 32 bits")
    width = result["ir_bits"]
    opcodes = result["opcodes"].get("USERCODE", [])
    if width < 2 or not opcodes or any(
        len(op) != width or not re.fullmatch("[01]+", op) or "0" not in op
        for op in opcodes
    ):
        raise ValueError("USERCODE requires concrete non-BYPASS opcode encodings")

    lines = ["// Configure tap.ir_bits and its IDCODE policy before this call."]
    for opcode in dict.fromkeys(opcodes):
        lsb_first = opcode[::-1]
        words = [f"32'h{int(lsb_first[i:i + 32][::-1], 2):08x}"
                 for i in range(0, width, 32)]
        queue = "'{" + ", ".join(words) + "}"
        lines.append(f"if (!tap.configure_usercode({queue}, 32'b{signature.lower()}))")
        lines.append('  $fatal(1, "Invalid BSDL USERCODE configuration");')
    return "\n".join(lines)


def compliance_pattern(value):
    """Decode the ordered port list and alternative IEEE 1149.1 patterns."""
    match = re.fullmatch(r"\s*\((.+)\)\s*\(([^()]*)\)\s*", value, re.S)
    if not match:
        raise ValueError("Invalid COMPLIANCE_PATTERNS attribute")
    ports = [re.sub(r"\s+", "", port.upper()) for port in match[1].split(",")]
    patterns = [pattern.strip().upper() for pattern in match[2].split(",")]
    if (len(set(ports)) != len(ports)
            or any(not re.fullmatch(r"[A-Z][A-Z0-9_]*(?:\([0-9]+\))?", port)
                   for port in ports)
            or any(len(pattern) != len(ports) or not re.fullmatch("[01X]+", pattern)
                   for pattern in patterns)):
        raise ValueError("Invalid compliance pin list or pattern width")
    return {"ports": ports, "patterns": patterns}


def parse(text):
    s=re.sub(r'--[^\n]*','',text)
    entity=re.search(r'\bentity\s+(\w+)\s+is\b',s,re.I)
    if not entity:
        raise ValueError("BSDL entity missing")
    result={"entity":entity[1],"attributes":{}}
    attrs=result["attributes"]
    constants={k.upper():v for k,v in re.findall(
        r'constant\s+(\w+)\s*:[^;]+?:=\s*([^;]+);',s,re.I)}
    for key,value in re.findall(r'attribute\s+(\w+)\s+of\s+\w+\s*:\s*entity\s+is\s+([^;]+);',s,re.I):
        attrs[key.upper()]=expand(value,constants)
    if "COMPLIANCE_PATTERNS" in attrs:
        result["compliance"] = compliance_pattern(attrs["COMPLIANCE_PATTERNS"])
    if "INSTRUCTION_LENGTH" not in attrs:
        raise ValueError("INSTRUCTION_LENGTH missing")
    result["ir_bits"]=int(attrs["INSTRUCTION_LENGTH"])
    result["opcodes"]={n.upper():[v.strip() for v in b.split(",")] for n,b in
        re.findall(r'(\w+)\s*\(([^)]+)\)',attrs.get("INSTRUCTION_OPCODE",""))}
    result["cells"]={n:[v.strip() for v in b.split(",")] for n,b in
        re.findall(r'(\d+)\s*\(((?:[^()]|\([^()]*\))*)\)',attrs.get("BOUNDARY_REGISTER",""))}
    return result
if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("source", type=Path)
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--sv", action="store_true")
    mode.add_argument("--tap-map", action="store_true")
    mode.add_argument("--usercode-sv", action="store_true")
    parser.add_argument("--preserve-x", action="store_true")
    args = parser.parse_args()
    parsed = parse(args.source.read_text(encoding="utf8"))
    unknown = "x" if args.preserve_x else "0"
    if args.tap_map:
        print(tap_map(parsed, unknown))
    elif args.usercode_sv:
        print(usercode_setup(parsed))
    elif args.sv:
        print(pad_bank(parsed, unknown))
    else:
        print(json.dumps(parsed, indent=2))
