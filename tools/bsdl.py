"""Extract common TAP attributes from one BSDL entity."""
import json,re,sys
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


def pad_bank(result, unknown="0"):
    """Emit a boundary shift register with parallel pins ordered by first cell."""
    cells={int(k):v for k,v in result["cells"].items()}
    count=int(result["attributes"].get("BOUNDARY_LENGTH",len(cells)))
    if not count or set(cells)!=set(range(count)):
        raise ValueError("Missing or noncontiguous boundary cells")
    pins=list(dict.fromkeys(v[1].upper() for _,v in sorted(cells.items()) if v[1]!="*"))
    if not pins:
        raise ValueError("No parallel pins")
    n=len(pins)
    lines=["module bsdl_pad_bank(input logic tck,trst_n,cap,shift,update,extest,tdi,",
           f" input logic [{n-1}:0] pad_in,core_out,core_oe,",
           f" output logic [{n-1}:0] pad_out,pad_oe,core_in,output wire tdo);",
           f" logic [{count-1}:0] sr,latched,sample;",
           " assign tdo=sr[0];"," always_comb begin",
           "   pad_out=core_out; pad_oe=core_oe; core_in=pad_in; sample='0;"]
    if unknown not in ("0","1","x"):
        raise ValueError("Unknown reset policy")
    safe=[unknown]*count
    controls={}
    for i,fields in cells.items():
        if fields[2].upper() in ("BIDIR","OUTPUT3"):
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
        if kind in ("INPUT","OBSERVE_ONLY","BIDIR"):
            lines.append(f"   sample[{i}]=pad_in[{j}];")
            if kind in ("INPUT","BIDIR"):
                lines.append(f"   if(extest) core_in[{j}]=latched[{i}];")
        if kind in ("OUTPUT2","OUTPUT3","BIDIR"):
            if kind!="BIDIR":
                lines.append(f"   sample[{i}]=core_out[{j}];")
            enable="1'b1"
            if kind!="OUTPUT2":
                ctl,disable_value=int(opts[0]),int(opts[1])
                if cells[ctl][2].upper() not in ("CONTROL","CONTROLR") or disable_value not in (0,1):
                    raise ValueError("Invalid control cell")
                enable=f"(latched[{ctl}]!=1'b{disable_value})"
                lines.append(f"   sample[{ctl}]=core_oe[{j}] ^ 1'b{disable_value};")
            value=f"latched[{i}]"
            if kind!="OUTPUT2" and len(opts)>2 and opts[2].upper() in ("0","1"):
                value=f"({enable}?latched[{i}]:1'b{opts[2]})"
                enable="1'b1"
            lines.append(f"   if(extest) begin pad_out[{j}]={value}; pad_oe[{j}]={enable}; end")
        elif kind not in ("INPUT","OBSERVE_ONLY"):
            raise ValueError("Unsupported boundary function "+kind)
    lines+=[" end"," always_ff @(posedge tck or negedge trst_n)",
            "   if(!trst_n) sr<='0; else if(cap) sr<=sample;",
            f"   else if(shift) sr<=(sr>>1) | ({count}'(tdi)<<{count-1});",
            " always_ff @(negedge tck or negedge trst_n)",
            f"   if(!trst_n) latched<={count}'b{''.join(safe)}; else if(update) latched<=sr;",
            "endmodule"]
    # Optional resolved wrapper, with weak drive only when the associated
    # boundary output is disabled. External drivers use the same tri nets.
    lines += [f"module bsdl_board #(parameter logic [{n-1}:0] PULL_UP='0, PULL_DOWN='0)(",
              " input logic tck,trst_n,cap,shift,update,extest,tdi,",
              f" input logic [{n-1}:0] core_out,core_oe,",
              f" inout tri [{n-1}:0] pads, output wire [{n-1}:0] core_in,output wire tdo);",
              f" wire [{n-1}:0] pad_out,pad_oe;",
              " bsdl_pad_bank bank(.pad_in(pads),.*);",
              f" for(genvar j=0;j<{n};j++) begin : resolve_pad",
              "   assign pads[j]=pad_oe[j]?pad_out[j]:1'bz;",
              "   assign (weak1,weak0) pads[j]=PULL_UP[j]?1'b1:1'bz;",
              "   assign (weak1,weak0) pads[j]=PULL_DOWN[j]?1'b0:1'bz;",
              " end"]
    for _,(_,name,kind,_,*opts) in sorted(cells.items()):
        if kind.upper() in ("OUTPUT3","BIDIR") and len(opts)>2:
            value={"PULL0":"0","PULL1":"1","WEAK0":"0","WEAK1":"1"}.get(opts[2].upper())
            if value is not None:
                pin=pins.index(name.upper())
                lines.append(f" assign (weak1,weak0) pads[{pin}]=(extest && !pad_oe[{pin}])?1'b{value}:1'bz;")
    lines.append("endmodule")
    return "\n".join(lines)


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
    if "INSTRUCTION_LENGTH" not in attrs:
        raise ValueError("INSTRUCTION_LENGTH missing")
    result["ir_bits"]=int(attrs["INSTRUCTION_LENGTH"])
    result["opcodes"]={n.upper():[v.strip() for v in b.split(",")] for n,b in
        re.findall(r'(\w+)\s*\(([^)]+)\)',attrs.get("INSTRUCTION_OPCODE",""))}
    result["cells"]={n:[v.strip() for v in b.split(",")] for n,b in
        re.findall(r'(\d+)\s*\(((?:[^()]|\([^()]*\))*)\)',attrs.get("BOUNDARY_REGISTER",""))}
    return result
if __name__=="__main__":
    parsed=parse(Path(sys.argv[1]).read_text(encoding="utf8"))
    print(pad_bank(parsed,"x" if "--preserve-x" in sys.argv else "0") if "--sv" in sys.argv else json.dumps(parsed,indent=2))
