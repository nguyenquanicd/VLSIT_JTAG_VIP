"""Extract common TAP attributes from one BSDL entity."""
import json,re,sys
from pathlib import Path
def parse(text):
    s=re.sub(r'--[^\n]*','',text)
    entity=re.search(r'\bentity\s+(\w+)\s+is\b',s,re.I)
    if not entity:
        raise ValueError("BSDL entity missing")
    result={"entity":entity[1],"attributes":{}}
    attrs=result["attributes"]
    for key,value in re.findall(r'attribute\s+(\w+)\s+of\s+\w+\s*:\s*entity\s+is\s+([^;]+);',s,re.I):
        pieces=re.findall(r'"([^"]*)"',value)
        attrs[key.upper()]="".join(pieces) if pieces else value.strip()
    if "INSTRUCTION_LENGTH" not in attrs:
        raise ValueError("INSTRUCTION_LENGTH missing")
    result["ir_bits"]=int(attrs["INSTRUCTION_LENGTH"])
    result["opcodes"]={n.upper():[v.strip() for v in b.split(",")] for n,b in
        re.findall(r'(\w+)\s*\(([^)]+)\)',attrs.get("INSTRUCTION_OPCODE",""))}
    result["cells"]={n:[v.strip() for v in b.split(",")] for n,b in
        re.findall(r'(\d+)\s*\(([^)]+)\)',attrs.get("BOUNDARY_REGISTER",""))}
    return result
if __name__=="__main__":
    print(json.dumps(parse(Path(sys.argv[1]).read_text(encoding="utf8")),indent=2))
