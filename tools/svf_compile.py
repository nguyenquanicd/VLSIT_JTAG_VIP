#!/usr/bin/env python3
# SPDX-License-Identifier: Apache-2.0
"""Compile an SVF simulation stimulus file into checked jtag_if clock records."""

import argparse
import re
import sys
from dataclasses import dataclass
from decimal import Decimal, ROUND_CEILING, ROUND_FLOOR, localcontext
from pathlib import Path


TAP = {
    "RESET": ("IDLE", "RESET"),
    "IDLE": ("IDLE", "DRSELECT"),
    "DRSELECT": ("DRCAPTURE", "IRSELECT"),
    "IRSELECT": ("IRCAPTURE", "RESET"),
}
for prefix in ("DR", "IR"):
    TAP.update({
        prefix + "CAPTURE": (prefix + "SHIFT", prefix + "EXIT1"),
        prefix + "SHIFT": (prefix + "SHIFT", prefix + "EXIT1"),
        prefix + "EXIT1": (prefix + "PAUSE", prefix + "UPDATE"),
        prefix + "PAUSE": (prefix + "PAUSE", prefix + "EXIT2"),
        prefix + "EXIT2": (prefix + "SHIFT", prefix + "UPDATE"),
        prefix + "UPDATE": ("IDLE", "DRSELECT"),
    })

STABLE = {"RESET", "IDLE", "DRPAUSE", "IRPAUSE"}
SCAN_FIELD = re.compile(r"\s*(TDI|TDO|MASK|SMASK)\s*\(([0-9A-F\s]+)\)")
REAL = re.compile(r"(?:\d+(?:\.\d*)?|\.\d+)(?:E[+-]?\d+)?")
TRST_MODE = {"ON": 0, "OFF": 1, "Z": 2}
PIO_RECORD = 0xffffffff
SCK_RECORD = 0xfffffffe


@dataclass
class Scan:
    length: int = 0
    tdi: int = 0
    tdo: int | None = None
    mask: int = 0
    smask: int = 0


class Compiler:
    def __init__(self, max_tck, tck_hz, pio_pins=None, sck_half_cycles=None):
        self.max_tck = max_tck
        self.tck_hz = tck_hz
        self.frequency_limit = None
        self.clocks = 0
        self.records = []
        self.warnings = []
        self.trst_mode = None
        self.trst_records = 0
        self.pio_records = 0
        self.pio_pins = pio_pins or {}
        self.pio_map = []
        self.sck_half_cycles = sck_half_cycles
        self.sck_dwell_periods = 0
        self.tap_commands_started = False
        self.state = "RESET"
        self.scan_fields = {name: Scan() for name in ("SIR", "SDR", "HIR", "HDR", "TIR", "TDR")}
        self.scan_end = {"IR": "IDLE", "DR": "IDLE"}
        self.run_state = self.run_end = "IDLE"
        self.emit(1, count=5)

    def emit(self, tms, tdi=0, expect=2, count=1):
        if self.trst_mode == "ON" and (tms, tdi, expect) != (1, 0, 2):
            raise ValueError("release TRST before leaving TAP reset or scanning")
        if self.clocks + count > self.max_tck:
            raise ValueError("clock plan exceeds --max-tck")
        self.clocks += count
        if (self.records and 0 < self.records[-1][0] <= self.max_tck
                and self.records[-1][1:] == (tms, tdi, expect)):
            previous, *_ = self.records.pop()
            count += previous
        self.records.append((count, tms, tdi, expect))

    def trst(self, mode):
        if self.trst_mode == "ABSENT":
            raise ValueError("TRST is declared absent")
        if mode == "ABSENT":
            if self.tap_commands_started or self.trst_records:
                raise ValueError("place TRST ABSENT before TAP commands and other TRST modes")
        elif mode in TRST_MODE:
            if self.trst_records >= self.max_tck:
                raise ValueError("TRST record count exceeds --max-tck")
            self.records.append((0, TRST_MODE[mode], 0, 0))
            self.trst_records += 1
            if mode == "ON":
                self.state = "RESET"
        else:
            raise ValueError("expected TRST ON, OFF, Z or ABSENT")
        self.trst_mode = mode

    def map_pio(self, args):
        if self.tap_commands_started or self.pio_map:
            raise ValueError("place a single PIOMAP before TAP commands")
        group = re.fullmatch(r"\(([^()]*)\)", args)
        fields = group[1].split() if group else []
        if not fields or len(fields) % 2 or len(fields) > 64:
            raise ValueError("expected PIOMAP with 1 to 32 column and name pairs")
        pairs = list(zip(fields[::2], fields[1::2]))
        names = fields[1::2]
        if len(set(names)) != len(names) or any(name not in self.pio_pins for name in names):
            raise ValueError("PIOMAP names must be unique and bound with --pio-pin")
        directions = {"IN", "OUT", "INOUT"}
        if all(field in directions for field, _ in pairs):
            self.pio_map = [(self.pio_pins[name], direction) for direction, name in pairs]
        elif all(field.isdecimal() for field, _ in pairs):
            columns = sorted((int(column), name) for column, name in pairs)
            if [column for column, _ in columns] != list(range(1, len(pairs) + 1)):
                raise ValueError("numeric PIOMAP columns must cover 1 through the vector length")
            self.pio_map = [(self.pio_pins[name], "INOUT") for _, name in columns]
        else:
            raise ValueError("PIOMAP must use directions or numeric columns consistently")

    def pio(self, args):
        group = re.fullmatch(r"\(([^()]*)\)", args)
        vector = "".join(group[1].split()) if group else ""
        if not self.pio_map or len(vector) != len(self.pio_map):
            raise ValueError("PIO vector width must match a preceding PIOMAP")
        if self.pio_records >= self.max_tck:
            raise ValueError("PIO record count exceeds --max-tck")
        drive = high = detect = unknown = 0
        for symbol, (slot, direction) in zip(vector, self.pio_map):
            allowed = {"IN": "HLZ", "OUT": "UDX", "INOUT": "HLZUDX"}[direction]
            if symbol not in allowed:
                raise ValueError(f"PIO symbol {symbol} is invalid for {direction} slot {slot}")
            pin = 1 << slot
            if symbol in "HL":
                drive |= pin
            if symbol in "HU":
                high |= pin
            if symbol in "UDX":
                detect |= pin
            if symbol == "X":
                unknown |= pin
        self.records.append((PIO_RECORD, drive, high, (unknown << 32) | detect))
        self.pio_records += 1

    def path(self, states):
        for state in states:
            if state not in TAP[self.state]:
                raise ValueError(f"invalid TAP transition {self.state} to {state}")
            self.emit(TAP[self.state].index(state))
            self.state = state

    def prepare_select(self):
        if self.state.endswith("PAUSE"):
            prefix = self.state[:2]
            self.path([prefix + "EXIT2", prefix + "UPDATE"])
        elif self.state == "RESET":
            self.path(["IDLE"])
        self.path(["DRSELECT"])

    def move_stable(self, destination, force_path=False):
        if destination == self.state and not force_path:
            return
        if destination == "IDLE":
            if self.state.endswith("PAUSE"):
                prefix = self.state[:2]
                self.path([prefix + "EXIT2", prefix + "UPDATE"])
            self.path(["IDLE"])
        elif destination == "RESET" and self.state == "RESET":
            self.path(["RESET"])
        else:
            self.prepare_select()
            if destination in {"IRPAUSE", "RESET"}:
                self.path(["IRSELECT"])
            if destination == "RESET":
                self.path(["RESET"])
            else:
                prefix = destination[:2]
                self.path([prefix + "CAPTURE", prefix + "EXIT1", destination])

    def scan_command(self, name, args):
        length_match = re.match(r"\d+\b", args)
        if not length_match:
            raise ValueError("missing scan length")
        length = int(length_match[0])
        if length > self.max_tck or (not length and name.startswith("S")):
            raise ValueError("invalid scan length")
        args = args[length_match.end():].strip()
        values = {}
        while args:
            match = SCAN_FIELD.match(args)
            if not match or match[1] in values:
                raise ValueError("invalid or duplicate scan field")
            value = int("".join(match[2].split()), 16)
            if value.bit_length() > length:
                raise ValueError(f"{match[1]} exceeds scan length")
            values[match[1]] = value
            args = args[match.end():].strip()
        previous = self.scan_fields[name]
        same_size = length == previous.length
        if length and not same_size and "TDI" not in values:
            raise ValueError("TDI is required for a new scan length")
        all_bits = (1 << length) - 1
        current = Scan(length, values.get("TDI", previous.tdi if same_size else 0),
                       values.get("TDO"), values.get("MASK", previous.mask if same_size else all_bits),
                       values.get("SMASK", previous.smask if same_size else all_bits))
        self.scan_fields[name] = current
        if not name.startswith("S"):
            return
        prefix = name[1:]
        fields = [self.scan_fields["H" + prefix], current, self.scan_fields["T" + prefix]]
        total = sum(field.length for field in fields)
        if self.clocks + total > self.max_tck:
            raise ValueError("scan exceeds the remaining clock budget")
        self.prepare_select()
        if prefix == "IR":
            self.path(["IRSELECT"])
        self.path([prefix + "CAPTURE", prefix + "SHIFT"])
        position = 0
        for field in fields:
            drive = field.tdi & field.smask
            expected = field.tdo or 0
            compare = field.mask if field.tdo is not None else 0
            for _ in range(field.length):
                position += 1
                self.emit(int(position == total), drive & 1, expected & 1 if compare & 1 else 2)
                drive >>= 1
                expected >>= 1
                compare >>= 1
        self.state = prefix + "EXIT1"
        ending = self.scan_end[prefix]
        self.path([ending] if ending != "IDLE" else [prefix + "UPDATE", "IDLE"])

    @staticmethod
    def time_in_clocks(seconds, frequency):
        with localcontext() as context:
            context.prec = len(seconds.as_tuple().digits) + len(frequency.as_tuple().digits)
            return seconds * frequency

    def runtest(self, words):
        if words and words[0] in STABLE:
            self.run_state = self.run_end = words.pop(0)
        if len(words) >= 2 and words[-2] == "ENDSTATE" and words[-1] in STABLE:
            self.run_end = words[-1]
            words = words[:-2]

        count = 0
        clock = "TCK"
        if len(words) >= 2 and words[1] in {"TCK", "SCK"}:
            clock = words[1]
            if not words[0].isdigit() or not 0 < int(words[0]) <= 0xffffffff:
                raise ValueError(f"RUNTEST {clock} count must be between 1 and 4294967295")
            count = int(words[0])
            words = words[2:]

        if clock == "SCK" and self.sck_half_cycles is None:
            raise ValueError("supply --sck-half-cycles for RUNTEST SCK")
        periods_per_pulse = self.sck_half_cycles if clock == "SCK" else 1
        if words or not count:
            if len(words) not in {2, 5} or words[1] != "SEC" or not REAL.fullmatch(words[0]):
                raise ValueError("expected RUNTEST minimum time in SEC")
            if not self.tck_hz:
                raise ValueError("supply --tck-hz for timed RUNTEST")
            minimum = Decimal(words[0])
            minimum_periods = self.time_in_clocks(minimum, self.tck_hz).to_integral_value(
                rounding=ROUND_CEILING)
            if minimum_periods > self.max_tck:
                raise ValueError("RUNTEST minimum exceeds --max-tck")
            required = max(1, (int(minimum_periods) + periods_per_pulse - 1) // periods_per_pulse)
            cycles = max(count, required)
            if len(words) == 5:
                if words[2] != "MAXIMUM" or words[4] != "SEC" or not REAL.fullmatch(words[3]):
                    raise ValueError("expected RUNTEST MAXIMUM time in SEC")
                maximum = Decimal(words[3])
                if maximum <= minimum:
                    raise ValueError("RUNTEST maximum must exceed minimum")
                if clock == "TCK" and count and self.frequency_limit is not None:
                    if self.time_in_clocks(maximum, self.frequency_limit) < count:
                        raise ValueError("RUNTEST TCK count cannot fit MAXIMUM at the FREQUENCY ceiling")
                maximum_periods = self.time_in_clocks(maximum, self.tck_hz).to_integral_value(
                    rounding=ROUND_FLOOR)
                allowed = int(min(maximum_periods, cycles * periods_per_pulse)) // periods_per_pulse
                if allowed < required:
                    raise ValueError(f"RUNTEST time window cannot fit whole {clock} periods")
                cycles = min(cycles, allowed)
                if self.state == self.run_state:
                    self.warnings.append(
                        "RUNTEST MAXIMUM bounds this dwell; a free-running TAP may have "
                        "already spent time in the run state before the command")
            count = cycles

        self.move_stable(self.run_state)
        if clock == "SCK":
            dwell = count * periods_per_pulse
            if self.sck_dwell_periods + dwell > self.max_tck:
                raise ValueError("RUNTEST SCK dwell exceeds --max-tck")
            self.records.append((SCK_RECORD, count, periods_per_pulse, 0))
            self.sck_dwell_periods += dwell
        else:
            self.emit(TAP[self.state].index(self.state), count=count)
        self.move_stable(self.run_end)

    def command(self, text):
        parts = text.split(maxsplit=1)
        name, args = parts[0], parts[1] if len(parts) == 2 else ""
        words = args.split()
        if name in {"SIR", "SDR", "STATE", "RUNTEST", "PIO"}:
            self.tap_commands_started = True
        if name in self.scan_fields:
            self.scan_command(name, args)
        elif name in {"ENDIR", "ENDDR"} and args in {"IDLE", name[3:] + "PAUSE"}:
            self.scan_end[name[3:]] = args
        elif name == "STATE" and words and words[-1] in STABLE:
            if len(words) == 1:
                self.move_stable(words[0], force_path=True)
            else:
                self.path(words)
        elif name == "RUNTEST":
            self.runtest(words)
        elif name == "TRST":
            self.trst(args)
        elif name == "PIOMAP":
            self.map_pio(args)
        elif name == "PIO":
            self.pio(args)
        elif name == "FREQUENCY" and not words:
            self.frequency_limit = None
        elif name == "FREQUENCY" and len(words) == 2 and words[1] == "HZ" and REAL.fullmatch(words[0]):
            limit = Decimal(words[0])
            if not self.tck_hz or not 0 < self.tck_hz <= limit:
                raise ValueError("supply --tck-hz at or below the SVF frequency limit")
            self.frequency_limit = limit
        else:
            raise ValueError(f"unsupported or invalid {name} command")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source", type=Path)
    parser.add_argument("output", type=Path)
    parser.add_argument("--max-tck", type=int, default=1_000_000)
    parser.add_argument("--tck-hz", type=Decimal)
    parser.add_argument("--sck-half-cycles", type=int, metavar="N")
    parser.add_argument("--pio-pin", metavar="NAME=SLOT", action="append", default=[])
    args = parser.parse_args()
    if not 5 <= args.max_tck <= 0x7fffffff:
        parser.error("--max-tck must be between 5 and 2147483647")
    if args.sck_half_cycles is not None and not 1 <= args.sck_half_cycles <= args.max_tck:
        parser.error("--sck-half-cycles must be between 1 and --max-tck")
    if args.tck_hz is not None and (not args.tck_hz.is_finite() or args.tck_hz <= 0):
        parser.error("--tck-hz must be finite and positive")
    if args.source.resolve() == args.output.resolve():
        parser.error("input and output must be different files")
    pio_pins = {}
    for binding in args.pio_pin:
        match = re.fullmatch(r"([^\s()=;]+)=([0-9]{1,2})", binding.upper())
        if not match or int(match[2]) >= 32:
            parser.error("--pio-pin must bind NAME to a slot between 0 and 31")
        name, slot = match[1], int(match[2])
        if name in pio_pins or slot in pio_pins.values():
            parser.error("--pio-pin names and slots must be unique")
        pio_pins[name] = slot
    try:
        text = re.sub(r"(?m)(?:!|//)[^\n]*", "", args.source.read_text()).upper()
        commands = text.split(";")
        if commands.pop().strip():
            raise ValueError("missing command terminator")
        compiler = Compiler(args.max_tck, args.tck_hz, pio_pins, args.sck_half_cycles)
        for index, statement in enumerate(commands, 1):
            if statement.strip():
                try:
                    compiler.command(statement.strip())
                except (ValueError, ArithmeticError) as error:
                    raise ValueError(f"statement {index}: {error}") from error
                for warning in compiler.warnings:
                    print(f"statement {index}: warning: {warning}", file=sys.stderr)
                compiler.warnings.clear()
        if compiler.sck_dwell_periods:
            version = 4
        elif compiler.pio_records:
            version = 3
        else:
            version = 2 if compiler.trst_records else 1
        signature = f"JTAG_CLOCK_PLAN_{version}"
        lines = [signature, *(f"{n} {m} {d} {x}" for n, m, d, x in compiler.records)]
        args.output.write_text("\n".join(lines) + "\n", encoding="ascii")
    except (OSError, ValueError) as error:
        parser.exit(1, f"{error}\n")


if __name__ == "__main__":
    main()
