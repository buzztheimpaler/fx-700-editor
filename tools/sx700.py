"""BOSS SX-700 bulk-dump parser (read-only; nothing here sends MIDI).

Layout notes and the evidence behind each field are in docs/SX-700_sysex_layout.md.
Confidence tags used below:
  manual   - stated in the SX-700 Owner's Manual (page cited)
  verified - observed in the dump AND checked against independent evidence
  inferred - fits the manual's parameter lists/ranges, not independently confirmed
  unknown  - position known, meaning not established
"""
from __future__ import annotations

from dataclasses import dataclass

HEADER = bytes([0xF0, 0x41])          # observed in every message
MODEL_ID = 0x7A                        # observed
CMD = 0x12                             # observed
PATCH_COUNT = 128
BLOCKS_PER_PATCH = 5                   # 4 x 128 + 1 x 76 data bytes (observed)
PATCH_NIBBLES = 588

ALGORITHMS = [f"A{i}" for i in range(1, 10)] + [f"B{i}" for i in range(1, 10)] + ["C1"]  # manual pp.24-26
EFFECTOR_IDS = {0: "EQ", 1: "DELAY", 2: "REVERB", 3: "MODULATION", 4: "RSS"}           # verified vs p.63 table
# Last entries: codes seen only in algorithm C1 patches (5/5), whose DELAY+MODULATION
# effector is "4Tap" + "4Voices P.Shifter" (p.26). The display calls MOD code 10 "4V-PS" (U96).
MOD_TYPES = ["Chors", "Flang", "Phase", "2V-HR", "2V-PS", "2BCho", "4V-HR", "4V-PS", "Rotry", "Space",
             "4V-PS (C1)"]
DLY_TYPES = ["Simple", "3Tap", "4Tap", "Stereo", "Quad", "Ducking", "BandPass", "4Tap (C1)"]   # 1: display "3 Tap" (U118); 7: display "4 TAP" (U96)
REV_TYPES = ["Room1", "Room2", "Room3", "Hall1", "Hall2", "Garage", "Plate", "NLR"]   # display shows "GARGE" for 5
RSS_TYPES = ["Paner", "Singl", "Dual", "Quad"]

# Parameter names after <Ctl, Typ>, in manual order (pages cited). Types whose pages
# have not been transcribed yet are absent and decode as raw "param N".
MOD_PARAMS = {
    0: ["Input", "Rate", "Depth", "CH-PD", "LFO", "Phase", "XMix", "MPanL", "MPanR"],            # p.28
    1: ["Input", "Rate", "Depth", "Manu", "Resnc±", "LFO", "Phase",   # Flanger Resnc is -100..100
        "MGtMd", "MGtSp", "MGtRt", "MGtWd"],                                                       # p.29
    2: ["Input", "PhMode", "Rate", "Depth", "Manu", "Resnc", "Phase"],                             # p.30
    # Harmonist: one slot beyond the manual list. The booklet calls it "Reserved". It equals the patch's own
    # number in user patches U3/U4/U5 and 0 in factory ones, so it may be a [TBL] source patch. Unconfirmed.
    3: ["Scale", "Key", "Invl1", "Invl2", "Lvl-1", "Pan-1", "Lvl-2", "Pan-2", "Detct", "HrSrc",
        "TblSrc?"],                                                                                # p.31
    4: ["PsMode", "PCrm1", "Fine1", "PCrm2", "Fine2", "Lvl-1", "Pan-1", "Lvl-2", "Pan-2",
        "PsDetct", "PsSrc"],                                                                         # p.33
    6: ["Scale", "Key", "Invl1", "Invl2", "Invl3", "Invl4", "Lvl-1", "Pan-1", "Lvl-2", "Pan-2",
        "Lvl-3", "Pan-3", "Lvl-4", "Pan-4", "Detct", "HrSrc", "TblSrc?"],                          # p.31
    7: ["PsMode", "PCrm1", "Fine1", "PCrm2", "Fine2", "PCrm3", "Fine3", "PCrm4", "Fine4",
        "Lvl-1", "Pan-1", "Lvl-2", "Pan-2", "Lvl-3", "Pan-3", "Lvl-4", "Pan-4",
        "PsDetct", "PsSrc"],                                                                         # p.33
    8: ["Speed", "HFast", "RFast", "HSlow", "RSlow", "H-Ris", "R-Ris", "H-Fal", "R-Fal", "R:H",
        "MicMode", "H-Dpt", "R-Dpt", "H-Trm", "R-Trm", "Difsn", "OD-SW", "Gain", "Drive", "OD-Lv"],  # p.34
    9: ["Input", "SpMode"],                                                                        # p.35
    # C1 pitch-shifter part: 4V-PS without Detct/PsSrc. Read off the U96 display (no manual list).
    10: ["PsMode", "PCrm1", "Fine1", "PCrm2", "Fine2", "PCrm3", "Fine3", "PCrm4", "Fine4",
         "Lvl-1", "Pan-1", "Lvl-2", "Pan-2", "Lvl-3", "Pan-3", "Lvl-4", "Pan-4"],
    5: ["Input", "Lo-Rt", "Lo-Dp", "Lo-PD", "LoLFO", "Lo-Ph", "Hi-Rt", "Hi-Dp", "Hi-PD",
        "HiLFO", "Hi-Ph", "Xover", "MxLev"],                                                       # p.28
}
DLY_PARAMS = {
    # C1 delay part: the 4Tap's timing parameters (levels/pans live in the C1 pitch-shifter part).
    # Read off the U96 display; the manual has no list.
    7: ["Dly-1", "Dly-2", "Dly-3", "Dly-4", "FbDly/PsOut", "FbLvl", "Tempo", "TpSrc",
        "Note1", "Note2", "Note3", "Note4", "NoteF"],
    0: ["Delay", "FbLvl", "D_Pan", "LDpFq", "LDpGn", "HDpFq", "HDpGn", "Tempo", "TpSrc", "Note"],  # p.36
    # 3Tap: Dly-2, Dly-3 and FbDly are percentages of Dly-1 (p.36), so they get distinct names.
    1: ["Dly-1", "Dly-2 %", "Dly-3 %", "FbDly %", "FbLvl", "D_Lv1", "D_Lv2", "D_Lv3",
        "DPan1", "DPan2", "DPan3", "LDpFq", "LDpGn", "HDpFq", "HDpGn", "Tempo", "TpSrc", "Note1"],  # p.36
    4: ["Dly-1", "Dly-2", "Dly-3", "Dly-4", "FbLv1", "FbLv2", "FbLv3", "FbLv4",
        "D_Lv1", "D_Lv2", "D_Lv3", "D_Lv4", "DPan1", "DPan2", "DPan3", "DPan4", "HDpFq", "HDpGn"],  # p.38
    5: ["Dly-1", "Dly-2", "Dly-3", "FbDly", "FbLvl", "D_Lv1", "D_Lv2", "D_Lv3",
        "DPan1", "DPan2", "DPan3", "HDpFq", "HDpGn", "DckMd", "DckSs", "DckDp", "DckRs",
        "Tempo", "TpSrc", "Note1", "Note2", "Note3", "NoteF"],                                     # p.38
    6: ["Dly-1", "Dly-2", "Dly-3", "Dly-4", "Dly-5", "FbLvl", "D_Lv1", "D_Lv2", "D_Lv3", "D_Lv4",
        "D_Lv5", "DPan1", "DPan2", "DPan3", "DPan4", "DPan5", "Freq1", "Freq2", "Freq3", "Freq4",
        "Freq5", "Q_1_2", "Q_345", "FlMix"],                                                       # p.39
    2: ["Dly-1", "Dly-2", "Dly-3", "Dly-4", "FbDly", "FbLvl", "D_Lv1", "D_Lv2", "D_Lv3", "D_Lv4",
        "DPan1", "DPan2", "DPan3", "DPan4", "HDpFq", "HDpGn", "Tempo", "TpSrc",
        "Note1", "Note2", "Note3", "Note4", "NoteF"],                                              # p.37
    # Booklet: slots 17-18 are NoteL/NoteR (Table 16 codes). With TpSrc "..." the display shows the stored code
    # (U51 1/1 = "<1/4"); with a tempo source it shows delay time / beat (U26 stores 8/8, shows 3/4 and 1.0).
    3: ["Dly-L", "Dly-R", "FbLvL", "FbLvR", "D_LvL", "D_LvR", "DPanL", "DPanR", "DpFqL", "DpGnL",
        "DpFqR", "DpGnR", "XFLvL", "XFLvR", "Tempo", "TpSrc", "NoteL", "NoteR"],  # p.37; booklet p.8
}
_HALL = ["RevTm", "PrDly", "RSize", "Dnsty", "ERLvl", "LoDFq", "LoDmp", "HiDFq", "HiDmp", "HiCut"]
_HALL_RL = ["RevTm", "PrDly", "RSize", "Dnsty", "ERLvl", "RlDns", "LoDFq", "LoDmp", "HiDFq", "HiDmp", "HiCut"]
REV_PARAMS = {
    # Room1's room size is in metres (5.6-32.6 m, stored in 0.1 m: U116 320 = "32.0"), unlike the other types' 1-10.
    0: ["RevTm", "PrDly", "RSize(m)", "Dnsty", "ERLvl", "RlDns", "LoDFq", "LoDmp", "HiDFq", "HiDmp", "HiCut",
        "GtMod", "GtThr", "GtATm", "GtHTm", "GtRTm"],                                              # p.42 Room1
    1: _HALL,                                                                                      # p.42 Room2
    2: _HALL_RL,                                                                                   # p.42 Room3
    3: _HALL,                                                                                      # p.42 Hall1
    4: _HALL_RL,                                                                                   # p.43 Hall2
    5: _HALL_RL,                                                                                   # p.43 Garage
    6: ["RevTm", "PrDly", "RSize", "Plate", "Brill", "Depth", "Dnsty", "ERLvl",
        "LoDFq", "LoDmp", "HiDFq", "HiDmp", "HiCut"],                                              # p.43 Plate
    7: ["PrDly", "Dnsty", "ERLvl", "NLR<>", "Ratio", "EnvT1", "EnvT2", "EnvT3", "EnvT4",
        "EnvL1", "EnvL2", "EnvL3", "FbDly", "FbLvl", "HiCut"],                                     # p.43 NLR
}
RSS_PARAMS = {
    0: ["PanSpd", "Dir", "Start", "Elev", "Trig"],   # p.45 ("Speed"; renamed to avoid the Rotary's Speed)
    1: ["Azmt", "Elev"],                                                                           # p.45
    2: ["Azmt1", "Azmt2", "Elev1", "Elev2", "RsLv1", "RsLv2"],                                     # p.46
    # Quad 3D: memory order differs from the manual's listing (p.46 lists Azmt1, Elev1, RsLv1, ...).
    # Order found from value ranges over 18 Quad patches, then confirmed on the U9 display (2026-11-24).
    3: ["Azmt1", "Elev1", "Azmt2", "Elev2", "Azmt3", "Elev3", "Azmt4", "Elev4",
        "RsLv1", "RsLv2", "RsLv3", "RsLv4"],
}
EQ_PARAMS = ["EqCtl", "LowFq", "LowGn", "Low_Q", "MidFq", "MidGn", "Mid_Q",
             "HigFq", "HigGn", "Hig_Q", "EQ_Gn"]                                                   # p.27
LEVEL_PARAMS = ["OUT_L", "OUT_R", "Dirct", "MBalL", "MBalR", "M_OUT", "DBalL", "DBalR", "D_OUT",
                "RBalL", "RBalR", "R_OUT", "3BalL", "3BalR", "3_OUT"]                              # pp.17-18
CTRL_FIELDS = ["Target", "Min", "Max", "Source", "Mode"]                                           # pp.18-19
# Control-assign Target codes: booklet Table 9 (PARAMETER NUMBER), 0x00-0xEF. The same numbers address
# the Temporary Patch Target Parameter Edit (61 00 00). Codes 28, 29, 60, 146, 164, 239 were also read off the
# display; their names here are spelled as the display shows them ("D_OUT", "Bypass"; booklet "D_Out", "BYPAS").
# Names in brackets disambiguate duplicates. Booklet: the parameters marked * (UNIT1-5, C1Trg..C3Mod, DlTyp,
# RvTyp, MdTyp, RsTyp, [TBL]) can't be chosen as a control target.
_TARGET_TABLE = """UNIT1 UNIT2 UNIT3 UNIT4 UNIT5 C1Trg C1Min C1Max C1Src C1Mod C2Trg C2Min C2Max C2Src C2Mod C3Trg C3Min C3Max C3Src C3Mod
DBalL DBalR MBalL MBalR RBalL RBalR 3BalL 3BalR OUT_L OUT_R DIRCT EqCtl EQ_Gn LowFq LowGn Low_Q MidFq MidGn Mid_Q HigFq
HigGn Hig_Q DlCtl DlTyp Delay Dly-L Dly-R Dly-1 Dly-2 Dly-3 Dly-4 Dly-5 FbDly FbLvl FbLvL FbLvR FbLv1 FbLv2 FbLv3 FbLv4
D_OUT D_LvL D_LvR D_Lv1 D_Lv2 D_Lv3 D_Lv4 D_Lv5 LDpFq LDpGn HDpFq HDpGn DpFqL DpFqR DpGnL DpGnR D_Pan DPanL DPanR DPan1
DPan2 DPan3 DPan4 DPan5 XFLvL XFLvR Tempo TpSrc Note NoteL NoteR Note1 Note2 Note3 Note4 NoteF DckMd DckSs DckDp DckRs
Freq1 Freq2 Freq3 Freq4 Freq5 Q_1_2 Q_345 FlMix RvCtl RvTyp RSize PrDly HiCut RevTm Dnsty ERLvl RlDns LoDFq LoDmp HiDFq
HiDmp R_Out Plate Brill Depth(Plate) NLR<> EnvT1 EnvT2 EnvT3 EnvT4 EnvL1 EnvL2 EnvL3 Ratio FbLvl(NLR) FbDly(NLR) GtMod GtThr GtATm GtHTm
GtRTm MdCtl MdTyp Rate Lo-Rt Hi-Rt Depth Lo-Dp Hi-Dp CH-PD Lo-PD Hi-PD LFO LoLFO HiLFO Phase Lo-Ph Hi-Ph XMix MPanL
MPanR Xover Input M_Out Speed HFast RFast HSlow RSlow H-Ris R-Ris H-Fal R-Fal R:H Mode(Rotary) Mode(Phaser) Mode(PS) Mode(Space) H-Dpt R-Dpt
H-Trm R-Trm OD-SW Gain Drive OD-Lv Difsn Manu Resnc Detct Scale Key Invl1 Invl2 Invl3 Invl4 Fine1 Fine2 Fine3 Fine4
Lvl-1 Lvl-2 Lvl-3 Lvl-4 Pan-1 Pan-2 Pan-3 Pan-4 [TBL] PCrm1 PCrm2 PCrm3 PCrm4 MGtMd MGtSp MGtRt MGtWd RsCtl RsTyp Speed(RSS)
Dir Start Trig Azmt Azmt1 Azmt2 Azmt3 Azmt4 Elev Elev1 Elev2 Elev3 Elev4 3_Out RsLv1 RsLv2 RsLv3 RsLv4 HRSrc/PsSrc Bypass""".split()
CTRL_TARGETS = dict(enumerate(_TARGET_TABLE))
CTRL_TARGETS_SEEN = {28, 29, 60, 146, 164, 239}   # read off the display
# Source: -1 = "..." (no controller), 0 = "ExPdl" (U2). CCs: raw - 5 = CC number (U1: 9 = "C#004",
# 16 = "C#011", 89 = "C#084"). 1 = "CtlSW" (U120). 2-5 presumably follow the manual's order (p.19).
CTRL_SOURCES = {-1: "...", 0: "ExPdl", 1: "CtlSW", 2: "PtBnd", 3: "AfTch", 4: "Note#", 5: "Veloc"}   # booklet Table 10
CTRL_MODES = {0: "Norml", 1: "Toggl"}   # U1 0 = "Norml", U120 1 = "Toggl"

# Effector blocks: (label, first nibble offset, end offset, type list, param table)
BLOCKS = [
    ("MODULATION", 0x0DC, 0x134, MOD_TYPES, MOD_PARAMS),
    ("DELAY", 0x134, 0x19C, DLY_TYPES, DLY_PARAMS),
    ("REVERB", 0x19C, 0x1E4, REV_TYPES, REV_PARAMS),
    ("RSS", 0x1E4, 0x21C, RSS_TYPES, RSS_PARAMS),
]


# System block at address 00 00 00 (6 bytes). Mapped 2026-11-24 by changing Utility settings on the
# front panel between two dumps. MIDI Channel and Device ID are NOT in this block (Device ID is only
# the header byte, = ID - 1, confirmed for IDs 1 and 5).
SYSTEM_FIELDS = [
    ("Standard Pitch", lambda v: f"{435 + v} Hz", "verified"),              # 05 -> 07 for 440 -> 442
    ("Bypass Mode", lambda v: {0: "BYPASS", 1: "MUTE"}.get(v, "?"), "verified"),
    # Booklet Table 1: byte 2 is BYPASS OFF(0)/ON(1), the current bypass state. Confirmed 2026-11-25: 01 in a dump
    # taken with BYPASS on (20261125-173005, pre-reset, since deleted), 00 in the other dumps. Omni isn't in the dump.
    ("Bypass", lambda v: {0: "OFF", 1: "ON"}.get(v, "?"), "verified"),
    ("Parameter Help", lambda v: {0: "OFF", 1: "ON"}.get(v, "?"), "verified"),
    # Display: raw 0F = "15", 0C = "12". The booklet's "1(0) - 15(14)" disagrees; the display wins.
    ("LCD Contrast", lambda v: str(v), "verified"),
    ("Rx PRG CHANGE", lambda v: {0: "OFF", 1: "ON"}.get(v, "?"), "booklet"),
]


@dataclass
class Msg:
    raw: bytes
    device: int
    addr: tuple
    data: bytes
    checksum: int

    @property
    def checksum_ok(self) -> bool:
        return (sum(self.addr) + sum(self.data) + self.checksum) % 128 == 0


def split_messages(blob: bytes) -> list[bytes]:
    out, i = [], 0
    while i < len(blob):
        if blob[i] != 0xF0:
            raise ValueError(f"expected F0 at byte {i}, got {blob[i]:02X}")
        j = blob.index(0xF7, i)
        out.append(blob[i:j + 1])
        i = j + 1
    return out


def parse_message(raw: bytes) -> Msg:
    if raw[:2] != HEADER or raw[3] != MODEL_ID or raw[4] != CMD:
        raise ValueError(f"unexpected header {raw[:5].hex(' ')}")
    return Msg(raw=raw, device=raw[2], addr=tuple(raw[5:8]), data=raw[8:-2], checksum=raw[-2])


def patch_block_address(patch: int, block: int) -> tuple:
    """patch 0..127 -> 3-byte address of its block 0..4 (observed: base = patch*0x10 + 4)."""
    a = patch * 0x10 + 4 + block
    return (a >> 7, a & 0x7F, 0x00)


class Dump:
    def __init__(self, blob: bytes):
        self.msgs = [parse_message(r) for r in split_messages(blob)]
        self.by_addr = {m.addr: m for m in self.msgs}

    def bad_checksums(self) -> list[tuple]:
        return [m.addr for m in self.msgs if not m.checksum_ok]

    def patch_nibbles(self, patch: int) -> bytes:
        return b"".join(self.by_addr[patch_block_address(patch, b)].data for b in range(BLOCKS_PER_PATCH))

    def patch(self, patch: int) -> "Patch":
        return Patch(patch, self.patch_nibbles(patch))

    def system_blocks(self) -> dict:
        return {a: m.data for a, m in self.by_addr.items() if a[0] == 0 and a[1] < 4}

    def device_id(self) -> int:
        """Front-panel MIDI DEVICE ID (header byte + 1; verified for IDs 1 and 5)."""
        ids = {m.device for m in self.msgs}
        if len(ids) != 1:
            raise ValueError(f"mixed device bytes {ids}")
        return ids.pop() + 1

    def system(self) -> list[tuple]:
        """(setting, raw, reading, confidence) for the 00 00 00 block."""
        data = self.by_addr[(0, 0, 0)].data
        return [(name, raw, fmt(raw), conf) for (name, fmt, conf), raw in zip(SYSTEM_FIELDS, data)]

    def program_map(self) -> list[int]:
        """Program Change Map: entry i (MIDI# i+1) -> patch index 0..127 (U-001 = 0)."""
        nib = self.by_addr[(0, 1, 0)].data + self.by_addr[(0, 2, 0)].data
        return [(nib[k] << 4) | nib[k + 1] for k in range(0, 256, 2)]


class Patch:
    def __init__(self, index: int, nib: bytes):
        if len(nib) != PATCH_NIBBLES:
            raise ValueError(f"patch {index + 1}: {len(nib)} nibbles, expected {PATCH_NIBBLES}")
        self.index, self.nib = index, nib

    def byte(self, o: int) -> int:
        return (self.nib[o] << 4) | self.nib[o + 1]

    def word(self, o: int) -> int:
        n = self.nib
        v = (n[o] << 12) | (n[o + 1] << 8) | (n[o + 2] << 4) | n[o + 3]
        return v - 0x10000 if v & 0x8000 else v

    @property
    def name(self) -> str:
        return bytes(self.byte(o) for o in range(0, 0x20, 2)).decode("latin-1")

    @property
    def algorithm(self) -> int:
        return self.byte(0x22)

    @property
    def units(self) -> list[int]:
        return [self.word(o) for o in range(0x24, 0x38, 4)]

    def anomalies(self) -> list[str]:
        out = []
        if any(b > 0x0F for b in self.nib[:0x21C]):
            out.append("nibble > 0x0F in packed area")
        if not all(0x20 <= ord(c) < 0x7F for c in self.name):
            out.append("non-ASCII byte in name")
        if sorted(self.units) != [0, 1, 2, 3, 4]:
            out.append("unit assignment is not a permutation of the 5 effectors")
        if not 0 <= self.algorithm < len(ALGORITHMS):
            out.append(f"algorithm byte {self.algorithm} out of range 0..18")
        # Level ranges: OUT_L/R reach 199 in factory patches; Dirct 101 = "Thru"; the rest 0..100.
        # U70's M_OUT is 570 and its display shows "100" (clamped), so out-of-range values do occur.
        for i, name in enumerate(LEVEL_PARAMS):
            v = self.word(0x74 + 4 * i)
            hi = 199 if name in ("OUT_L", "OUT_R") else (101 if name == "Dirct" else 100)
            if not 0 <= v <= hi:
                out.append(f"level {name} = {v} (outside 0..{hi})")
        for label, start, _end, types, _t in [("EQ", 0xB0, 0, [], {})] + BLOCKS:
            if self.word(start) not in (0, 1):
                out.append(f"{label} on/off = {self.word(start)}")
            if types and not 0 <= self.word(start + 4) < len(types):
                out.append(f"{label} type = {self.word(start + 4)}")
        return out

    def rows(self) -> list[tuple]:
        """(offset, group, name, raw, confidence) for every field."""
        r = [(0x00, "COMMON", "Name (16 chars)", repr(self.name), "verified"),
             (0x20, "COMMON", "?", self.byte(0x20), "unknown"),
             (0x22, "COMMON", "Algorithm", self.algorithm, "verified")]
        for u, o in enumerate(range(0x24, 0x38, 4), 1):
            r.append((o, "COMMON", f"Unit {u} effector", self.word(o), "verified"))
        for c in range(3):
            for f, name in enumerate(CTRL_FIELDS):
                o = 0x38 + (c * 5 + f) * 4
                v = self.word(o)
                # Field order Target, Min, Max, Source, Mode verified on the U1 display. A value counts as
                # display-verified when its code has been seen there.
                # CC sources (>= 6) follow raw - 5, seen at 9, 16, 89. Codes only the booklet covers say "booklet".
                seen = {"Target": v in CTRL_TARGETS_SEEN, "Source": v in (-1, 0, 1) or v >= 6,
                        "Mode": v in CTRL_MODES}.get(name, True)
                listed = {"Target": v in CTRL_TARGETS, "Source": v in CTRL_SOURCES}.get(name, False)
                r.append((o, f"CTRL {c + 1}", name, v,
                          "verified (display)" if seen else ("booklet" if listed else "unknown")))
        for i, name in enumerate(LEVEL_PARAMS):
            o = 0x74 + i * 4
            r.append((o, "LEVEL", name, self.word(o), "inferred"))
        for i, name in enumerate(EQ_PARAMS):
            o = 0xB0 + i * 4
            r.append((o, "EQ", name, self.word(o), "inferred"))
        for label, start, end, types, table in BLOCKS:
            typ = self.word(start + 4)
            r.append((start, label, "Ctl (on/off)", self.word(start), "inferred"))
            r.append((start + 4, label, "Type", typ, "verified"))
            names = table.get(typ)
            for k, o in enumerate(range(start + 8, end, 4)):
                if names is not None and k < len(names):
                    r.append((o, label, names[k], self.word(o), "inferred"))
                elif names is not None:
                    r.append((o, label, "(unused for this type)", self.word(o), "inferred"))
                else:
                    r.append((o, label, f"param {k + 1}", self.word(o), "unknown"))
        # C1 delay with a tempo source: the unit uses Tempo x Note, not the stored Dly values.
        # U45 stores 39.4/30.0/46.7/53.2/52.2 ms, Notes 1/4, Tempo 120, TpSrc Manu, and displays 125 ms for all five.
        if self.word(0x138) == 7 and self.word(0x158) != 0:
            beat = 60000 / self.word(0x154) if self.word(0x154) else 0
            eff = []
            for label, o in (("1", 0x15C), ("2", 0x160), ("3", 0x164), ("4", 0x168), ("F", 0x16C)):
                frac = NOTE_FRACTIONS.get(self.word(o))
                eff.append(f"{label}:{beat * frac:.1f}" if frac else f"{label}:stored")
            r.append((0x13C, "DELAY", "effective times (Tempo x Note) ms", "  ".join(eff), "verified (display)"))
        # Harmonist [TBL] user scale (p.31-32): 4 rows x 12 input notes C..B, raw - 24 = semitones.
        mod = self.word(0x0E0)
        rows = ["V1", "v1", "V2", "v2"] if mod == 3 else ["V1", "V2", "V3", "V4"]
        conf = "inferred" if mod in (3, 6) else "inferred; unused (Modulation is not a Harmonist)"
        for i, label in enumerate(rows):
            row = self.nib[0x21C + 12 * i:0x21C + 12 * (i + 1)]
            r.append((0x21C + 12 * i, "SCALE TBL", f"Out[{label}] C..B",
                      " ".join(f"{b - 24:+d}" for b in row), conf))
        out = []
        for off, group, name, raw, conf in r:
            type_ok = (name == "Ctl (on/off)" or group not in CONFIRMED_TYPE
                       or self.word(CONFIRMED_TYPE[group][0]) in CONFIRMED_TYPE[group][1])
            if (group, name) in DISPLAY_CONFIRMED and type_ok:
                conf = "verified (display)"
            if name in UNKNOWN_FIELDS:
                # Stereo-delay NoteL/NoteR: the display shows the stored code when TpSrc is "..." (U51 1 = "<1/4",
                # U19 0 = "..."), but with a tempo source it shows delay time / beat instead (U26, U119).
                conf = "verified (display)" if self.word(0x178) == 0 else "stored; display shows time / beat"
            out.append((off, group, name, raw, conf))
        return out


# Frequency parameters share one semitone-step scale: confirmed on the U8 display
# (Hall2 LoDFq 37 = 177 Hz, HiDFq 103 = 8,000 Hz, HiCut 114 = 15.1k) and it lands
# exactly on the manual's printed range ends (39=200, 43=250, 79=2.0k, 115=16.0k, 119=20.1k).
FREQ_PARAMS = {"LowFq", "MidFq", "HigFq", "LoDFq", "HiDFq", "HiCut", "DpFqL", "DpFqR", "HDpFq", "LDpFq", "Xover"}


# Frequency labels: booklet Table 11 (EQ/Damp Frequency Table), raw 0x00-0x77. One semitone per step, but the
# unit shows these table labels, not the formula. 19 entries were also read off the display and all match.
# Two entries break the semitone pattern: raw 80 "2.19k" (formula 2.12k), confirmed on the U30/U33 display, so
# it's the unit's own label; raw 1 "23" (formula 22) is probably the same and isn't used by any patch.
_FREQ_TABLE = """20 23 24 25 27 28 30 32 34 36 38 40 42 45 47 50
53 56 59 63 67 71 75 80 84 89 94 100 106 112 118 126
133 141 150 158 167 177 188 200 211 223 236 250 265 281 298 315
334 354 375 397 421 446 472 500 530 562 595 630 668 708 750 794
841 891 944 1.00k 1.06k 1.12k 1.19k 1.26k 1.33k 1.42k 1.49k 1.58k 1.68k 1.78k 1.88k 2.00k
2.19k 2.24k 2.38k 2.52k 2.67k 2.83k 2.99k 3.17k 3.36k 3.56k 3.77k 4.00k 4.24k 4.49k 4.75k 5.04k
5.34k 5.65k 5.99k 6.35k 6.73k 7.12k 7.55k 8.00k 8.46k 8.98k 9.51k 10.1k 10.6k 11.3k 11.9k 12.7k
13.4k 14.2k 15.1k 16.0k 16.9k 17.9k 19.0k 20.1k""".split()
FREQ_LABELS = {i: (f"{t[:-1]} kHz" if t.endswith("k") else f"{t} Hz") for i, t in enumerate(_FREQ_TABLE)}


def freq_hz(v: int) -> float:
    return 1000.0 * 2 ** ((v - 67) / 12)


# Fields whose position AND scaling were read back from the unit's own display (2026-11-24, U8).
# Effect-parameter fields count only for the effect type that was checked on U8.
DISPLAY_CONFIRMED = {("EQ", n) for n in EQ_PARAMS} | {(b[0], "Ctl (on/off)") for b in BLOCKS} | {
    ("LEVEL", n) for n in LEVEL_PARAMS} | {
    ("REVERB", n) for n in ("RevTm", "PrDly", "RSize", "Dnsty", "ERLvl", "RlDns",
                            "LoDFq", "LoDmp", "HiDFq", "HiDmp", "HiCut",
                            "NLR<>", "Ratio", "EnvT1", "EnvT2", "EnvT3", "EnvT4", "EnvL1", "EnvL2", "EnvL3",
                            "FbDly", "FbLvl")} | {
    ("RSS", n) for n in ("Azmt1", "Azmt2", "Azmt3", "Azmt4", "Elev1", "Elev2", "Elev3", "Elev4",
                         "RsLv1", "RsLv2", "RsLv3", "RsLv4", "PanSpd", "Dir", "Start", "Elev", "Trig")} | {
    ("DELAY", n) for n in ("Dly-L", "Dly-R", "FbLvL", "FbLvR", "D_LvL", "D_LvR", "DPanL", "DPanR",
                           "DpFqL", "DpGnL", "DpFqR", "DpGnR", "XFLvL", "XFLvR", "Tempo", "TpSrc")} | {
    ("MODULATION", n) for n in ("Scale", "Key", "Invl1", "Invl2", "Lvl-1", "Pan-1", "Lvl-2", "Pan-2",
                                "Detct", "HrSrc",
                                "PsMode", "PCrm1", "Fine1", "PCrm2", "Fine2", "PCrm3", "Fine3", "PCrm4",
                                "Fine4", "Lvl-3", "Pan-3", "Lvl-4", "Pan-4", "PsDetct", "PsSrc",
                                "Speed", "HFast", "RFast", "HSlow", "RSlow", "H-Ris", "R-Ris", "H-Fal",
                                "R-Fal", "R:H", "MicMode", "H-Dpt", "R-Dpt", "H-Trm", "R-Trm", "Difsn",
                                "OD-SW", "Gain", "Drive", "OD-Lv",
                                "Input", "Rate", "Depth", "Manu", "Resnc±", "LFO", "Phase",
                                "MGtMd", "MGtSp", "MGtRt", "MGtWd",
                                "CH-PD", "XMix", "MPanL", "MPanR", "PhMode", "Resnc",
                                "Lo-Rt", "Lo-Dp", "Lo-PD", "LoLFO", "Lo-Ph", "Hi-Rt", "Hi-Dp", "Hi-PD",
                                "HiLFO", "Hi-Ph", "Xover", "MxLev", "Invl3", "Invl4", "SpMode")} | {
    ("DELAY", n) for n in ("Dly-1", "Dly-2", "Dly-3", "Dly-4", "Dly-5", "FbLvl",
                           "D_Lv1", "D_Lv2", "D_Lv3", "D_Lv4", "D_Lv5",
                           "DPan1", "DPan2", "DPan3", "DPan4", "DPan5",
                           "Freq1", "Freq2", "Freq3", "Freq4", "Freq5", "Q_1_2", "Q_345", "FlMix",
                           "FbDly", "FbDly/PsOut", "Note1", "Note2", "Note3", "Note4", "NoteF",
                           "HDpFq", "HDpGn", "Dly-2 %", "Dly-3 %", "FbDly %", "LDpFq", "LDpGn",
                           "FbLv1", "FbLv2", "FbLv3", "FbLv4", "DckMd", "DckSs", "DckDp", "DckRs",
                           "Delay", "D_Pan", "Note")} | {
    ("REVERB", n) for n in ("RSize(m)", "GtMod", "GtThr", "GtATm", "GtHTm", "GtRTm", "Plate", "Brill", "Depth")}
# Effect types checked on the display: Hall2 (U8), Dual 3D (U8), Quad 3D (U9), Stereo delay (U26, U19,
# U119), 2V Harmonist (U5), 4V Pitch Shifter (U78), Rotary (U40), Flanger (U13), Band Pass delay (U22).
CONFIRMED_TYPE = {"REVERB": (0x1A0, {0, 1, 2, 3, 4, 5, 6, 7}),   # + Garage (U15), Plate (U29) "RSS": (0x1E8, {0, 2, 3}), "DELAY": (0x138, {0, 1, 2, 3, 4, 5, 6, 7}),
                  # + Simple delay, Room1 (U116)
                  # + Ducking, Room3 (U63)
                  # + 4Tap, Hall1, Panner (U11), 3Tap, NLR (U21), Quad delay, Room2 (U50)
                  "MODULATION": (0x0E0, {0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10})}  # + 2V PS (U2), Chorus (U47), Phaser
                                                                            #   (U25), 2BCho (U125), 4V-HR (U3), Space (U12)
UNKNOWN_FIELDS = {"NoteL", "NoteR"}   # displayed value depends on TpSrc; see rows()
# Booklet Table 15; 0-3 also seen on the display (U19, U26, U118, U119). 4.. = MIDI CC, CC = raw - 3
# (CC1-31 at 4-34, CC64-95 at 67-98).
TEMPO_SOURCES = {0: "...", 1: "Manu", 2: "CtlSW", 3: "MIDI"}
# Booklet Table 16. 0, 1, 2, 5, 7, 8 also seen on the display (U96/U17/U51). Raw 1 shows "<" + a 16th-note
# symbol with no fraction (U51): shorter than 1/4 beat.
NOTE_CODES = {0: "...", 1: "<1/4", 2: "1/4", 3: "1/3", 4: "3/8", 5: "1/2", 6: "2/3", 7: "3/4", 8: "1.0"}
NOTE_FRACTIONS = {2: 1 / 4, 3: 1 / 3, 4: 3 / 8, 5: 1 / 2, 6: 2 / 3, 7: 3 / 4, 8: 1.0}   # of one beat


def gain_db(raw: int) -> str:
    """Booklet Table 12: raw 0 = -36.0 dB in 1 dB steps up to 24 = -12.0, then 0.5 dB steps (48 = 0.0, 72 = +12.0).
    Both parts match the display: U70/U8 (0.5 dB steps), U14/U121/U122 22 = "-14.0", U95 17 = "-19.0"."""
    if not 0 <= raw <= 72:
        return "?"
    return f"{raw - 36:+.1f} dB" if raw < 24 else f"{(raw - 48) / 2:+.1f} dB"


def delay_ms(raw: int) -> str:
    """Delay times are stored in 0.1 ms. The display shows one decimal below 100 ms ("46.0", "80.0") and whole
    ms from 100 up ("125", "500"); no stored value >= 100 ms has a tenths digit, so the step there is 1 ms."""
    return f"{raw / 10:.1f} ms" if raw < 1000 else f"{raw // 10} ms"


def azimuth(v: int) -> str:
    """6 degrees per step, 30 = front; confirmed: 45 = R90, 15 = L90 (U8 Dual 3D)."""
    d = (v - 30) * 6
    return "0" if d == 0 else (f"R{d}" if d > 0 else f"L{-d}")


def describe(group: str, name: str, raw) -> str:
    """Human reading of a raw value, only where the encoding is established or inferred."""
    if name == "Algorithm":
        return f"{ALGORITHMS[raw]} (#{raw + 1})" if 0 <= raw < len(ALGORITHMS) else "?"
    if name.startswith("Unit "):
        return EFFECTOR_IDS.get(raw, "?")
    if name == "Type":
        types = {b[0]: b[3] for b in BLOCKS}[group]
        return types[raw] if 0 <= raw < len(types) else "?"
    if not isinstance(raw, int):
        return ""
    if name == "FbDly/PsOut":   # C1 only: U17 raw 0 = "PsOut" (feedback from the pitch shifters, p.26); else ms
        return "PsOut" if raw == 0 else delay_ms(raw)
    if name in ("EqCtl", "Ctl (on/off)"):
        return {0: "OFF", 1: "ON"}.get(raw, "?")
    if group == "LEVEL":   # all 15 confirmed on U8: balances like pans, Dirct 101 = "Thru", others as shown
        if name.endswith(("BalL", "BalR")):
            return f"{100 - raw}:{raw}"
        if name == "Dirct" and raw == 101:
            return "Thru"
        if name not in ("OUT_L", "OUT_R", "Dirct") and raw > 100:
            return f"100 (raw {raw} out of range; unit shows 100)"   # U70 M_OUT 570 -> "100"
        return str(raw)
    if name in ("LowGn", "MidGn", "HigGn", "EQ_Gn", "DpGnL", "DpGnR", "HDpGn", "LDpGn", "LoDmp", "HiDmp"):
        return gain_db(raw)
    # ---- encodings below this line are inferred from manual ranges + patch names, not display-checked
    if name.endswith(" %"):
        return f"{raw}%"
    if group == "DELAY" and (name == "Delay" or name.startswith("Dly-")):
        return delay_ms(raw)
    if group == "DELAY" and name.startswith(("FbLv", "FbLvl")):
        return f"{raw - 100:+d}"
    if name == "D_Pan" or name.startswith(("Pan-", "DPan")) or name in ("FlMix", "MxLev"):
        return f"{100 - raw}:{raw}"
    if group == "DELAY" and name.startswith("Freq"):   # note number, C0 = 0; U22 17 = "F(1)", 65 = "F(5)"
        names = "C C# D D# E F F# G G# A A# B".split()
        return f"{names[raw % 12]}{raw // 12} ({16.35 * 2 ** (raw / 12):.1f} Hz)"
    if name in ("Q_1_2", "Q_345"):
        # Confirmed: raw 6 = "8.0" (U117), 8 = "16.0" (U22), 9 = "24.0" (U48; not 2^4.5 = 22.6, so the unit uses
        # a label table). Raw 0-5 are guessed from the 2^(raw/2) pattern (1.0, 1.4, 2.0, 2.8, 4.0, 5.6).
        # Booklet Table 18 (6, 8, 9 also seen on the display).
        q = ["1.0", "1.4", "2.0", "2.8", "4.0", "5.6", "8.0", "11.2", "16.0", "24.0"]
        return q[raw] if 0 <= raw < len(q) else "?"
    if name.startswith("Invl"):
        # Diatonic steps around 14. Display names intervals: U5 14 = "Unison", 7 = "v Oct"; U3 0 = "vv Oct" (-2Oct),
        # 11 = "-4th", 21 = "^ Oct". Intervals between 1 and 2 octaves (raw 1-6, 22-27) not yet seen.
        k = raw - 14
        special = {0: "unison", 7: "+Oct", -7: "-Oct", 14: "+2Oct", -14: "-2Oct"}
        if k in special:
            return special[k]
        if abs(k) < 7:
            return f"{'+' if k > 0 else '-'}{['2nd', '3rd', '4th', '5th', '6th', '7th'][abs(k) - 1]}"
        return f"{k:+d} steps"
    if name == "Key":
        return "C C# D D# E F F# G G# A A# B".split()[raw] if 0 <= raw < 12 else "?"
    if name == "Scale":
        return {0: "Major", 1: "Minor"}.get(raw, "?")
    if name == "Detct":   # 0 confirmed on U5; 1, 2 by manual list order (p.31)
        return {0: "Norml", 1: "Lch", 2: "Rch"}.get(raw, "?")
    if name == "HrSrc":   # 0 confirmed on U5; 1, 2 by manual list order
        return {0: "Gnrl1", 1: "Gnrl2", 2: "Vocal"}.get(raw, "?")
    if name in ("PsDetct", "PsSrc"):
        # Same codes as the Harmonist: U2 (Mode Mono) shows PsDetct 0 = "Normal", PsSrc 1 = "Gnrl2".
        # In any other Mode the display shows "..." whatever the raw value (U78, p.34).
        codes = {"PsDetct": ["Norml", "Lch", "Rch"], "PsSrc": ["Gnrl1", "Gnrl2", "Vocal"]}[name]
        txt = codes[raw] if 0 <= raw < 3 else "?"
        return f"{txt} (shows ... unless Mode=Mono)"
    if name == "PsMode":   # 0-based over "1,2,3,4,5,Mono" (p.33); raw 3 = "4" confirmed on U78
        return ["1", "2", "3", "4", "5", "Mono"][raw] if 0 <= raw < 6 else "?"
    if name.startswith("PCrm"):
        return f"{raw - 24:+d} semi"
    if name.startswith("Fine"):
        return f"{raw - 50:+d}"
    if name == "Resnc±":
        return f"{raw - 100:+d}"
    if name in ("HFast", "RFast", "HSlow", "RSlow"):
        return f"{raw / 100:.2f} Hz"
    if name == "Speed":
        return {0: "SLOW", 1: "FAST"}.get(raw, "?")
    if name == "R:H":   # U40: 55 = "45:55"
        return f"{100 - raw}:{raw}"
    if name == "MicMode":   # U40: 0 = "OfMic"
        return {0: "OfMic", 1: "OnMic"}.get(raw, "?")
    if name in ("OD-SW", "DckMd"):   # U40 OD-SW 1 = "ON"; U63 DckMd 1 = "ON"
        return {0: "OFF", 1: "ON"}.get(raw, "?")
    if name == "RSize(m)":
        return f"{raw / 10:.1f} m"
    if name == "GtMod":   # U116 0 = "Thru"; 1, 2 by manual order (Thru, Duck, Gate)
        return {0: "Thru", 1: "Duck", 2: "Gate"}.get(raw, "?")
    if name in ("Low_Q", "Mid_Q", "Hig_Q"):
        # Q = v/10, confirmed on U70 (3 = 0.3, 10 = 1.0, 100 = 10.0). 2 = "Shelv" for Low/High,
        # confirmed on U8 Low_Q. Mid has no Shelv option and never goes below 3.
        return "Shelv" if raw == 2 and name != "Mid_Q" else f"{raw / 10:.1f}"
    if name in FREQ_PARAMS:
        if raw in FREQ_LABELS:
            return FREQ_LABELS[raw]
        f = freq_hz(raw)   # approximate: the unit uses a label table that can differ in the last digit
        return "≈" + (f"{f:.0f} Hz" if f < 1000 else (f"{f / 1000:.2f} kHz" if f < 10000 else f"{f / 1000:.1f} kHz"))
    if name.startswith(("Dly-", "FbDly")) and group == "DELAY":
        return delay_ms(raw)
    if name in ("FbLvL", "FbLvR", "XFLvL", "XFLvR", "FbLvl") and group == "DELAY":
        return f"{raw - 100:+d}"
    if name in ("DPanL", "DPanR", "MPanL", "MPanR") or name.startswith("DPan"):
        return f"{100 - raw}:{raw}"
    if name == "Input":
        return {0: "Mono", 1: "Stero"}.get(raw, "?")
    if name in ("LFO", "LoLFO", "HiLFO"):
        return ["Tri", "Sin", "Exp", "Ofw1", "Ofw2"][raw] if 0 <= raw < 5 else "?"   # Flanger has 5 (p.29)
    if name == "MGtMd":
        return {0: "OFF", 1: "E", 2: "D+E"}.get(raw, "?")
    if name == "Phase":
        return f"{raw} deg"
    if name == "PhMode":   # U25: 0 = "4Stag"
        return {0: "4Stag", 1: "8Stag"}.get(raw, "?")
    if name == "SpMode":   # manual order (p.35); U12 raw 5 = "2+4" confirmed
        return ["1", "2", "3", "4", "1+4", "2+4", "3+4"][raw] if 0 <= raw < 7 else "?"
    if name in ("CH-PD", "Lo-PD", "Hi-PD"):   # 0.0-50.0 ms in 0.1 ms steps: U47 0 = "0.0", U125 200 = "20.0"
        return f"{raw / 10:.1f} ms"
    if name == "Tempo":
        return f"{raw} BPM"
    if name == "TpSrc":
        return TEMPO_SOURCES.get(raw, f"C#{raw - 3:03d}" if 4 <= raw <= 98 else "?")
    if name in ("Note", "Note1", "Note2", "Note3", "Note4", "NoteF", "NoteL", "NoteR"):
        return NOTE_CODES.get(raw, "?")
    if name == "PrDly":
        return f"{raw} ms"
    if name == "RevTm":
        return f"{raw / 100:.2f} s"
    if group == "RSS" and name.startswith(("Azmt", "Start")):
        return azimuth(raw)
    if group == "RSS" and name.startswith("Elev"):
        return f"{(raw - 3) * 18:+d}" if raw != 3 else "0"   # 18 deg/step: U8 3 = "0", U9 4 = "+18"
    if group == "RSS" and name == "Dir":
        # Booklet Table 19; U11 5 = "CW" and U120 8 = "CCW 2" also seen on the display.
        dirs = ["CW 5", "CW 4", "CW 3", "CW 2", "CW 1", "CW", "CCW", "CCW 1", "CCW 2", "CCW 3", "CCW 4", "CCW 5"]
        return dirs[raw] if 0 <= raw < len(dirs) else "?"
    if group == "RSS" and name == "Trig":
        return {0: "...", 1: "CtlSW", 2: "Signl"}.get(raw, "?")   # booklet p.11; 0 and 1 seen on the display
    if group == "REVERB" and name == "FbLvl":   # NLR feedback -100..100 (p.43); raw - 100 inferred like the delays
        return f"{raw - 100:+d}"
    if group == "REVERB" and name == "NLR<>":   # manual order L->R, Norml, L<-R (p.43); inferred
        return {0: "L->R", 1: "Norml", 2: "L<-R"}.get(raw, "?")
    if group == "REVERB" and name == "Ratio":
        return f"{raw}%"
    if group.startswith("CTRL"):
        if name == "Target":
            return CTRL_TARGETS.get(raw, f"code {raw} (not yet mapped)")
        if name == "Source":
            return CTRL_SOURCES.get(raw, f"C#{raw - 5:03d}" if raw >= 6 else "?")
        if name == "Mode":
            return CTRL_MODES.get(raw, "?")
    return ""
