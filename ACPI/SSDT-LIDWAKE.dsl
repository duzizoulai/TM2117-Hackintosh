/*
 * SSDT-LIDWAKE for this machine, written by macos/wake-ssdt-gen.sh (S0ixStandby).
 * A _PRW on \_SB.PC00.LPCB.H_EC.LID0 (it has none) pointing at EC GPE 0x6e.
 * Side effect: any EC event (battery, AC, charging, thermal) can then wake the
 * machine. Test on battery first, then on AC while charging, and watch
 * "Since boot ... dark wakes" in s0ix-status.sh. Not for the HP EliteBook
 * 840 G8 (EC dark wakes led to GFX0 hangs there).
 */
DefinitionBlock ("", "SSDT", 2, "S0IX", "LIDWAKE", 0x00000000)
{
    External (\_SB.PC00.LPCB.H_EC.LID0, DeviceObj)

    Scope (\_SB.PC00.LPCB.H_EC.LID0)
    {
        Method (_PRW, 0, NotSerialized)
        {
            If (_OSI ("Darwin"))
            {
                Return (Package (0x02) { 0x6e, 0x03 })
            }

            Return (Package (0x02) { 0x6e, Zero })
        }
    }
}
