#!/usr/bin/env python3
"""List MIDI input and output ports visible to CoreMIDI (read-only; opens nothing)."""
import mido

mido.set_backend("mido.backends.rtmidi")


def main() -> None:
    ins = mido.get_input_names()
    outs = mido.get_output_names()
    print(f"MIDI INPUTS ({len(ins)})  <- devices that send TO the Mac")
    for i, name in enumerate(ins):
        print(f"  in[{i}]  {name}")
    print(f"\nMIDI OUTPUTS ({len(outs)})  -> devices the Mac sends TO (listed only, never opened)")
    for i, name in enumerate(outs):
        print(f"  out[{i}] {name}")


if __name__ == "__main__":
    main()
