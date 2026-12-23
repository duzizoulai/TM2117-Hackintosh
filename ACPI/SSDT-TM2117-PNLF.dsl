DefinitionBlock ("", "SSDT", 2, "TM2117", "OLEDPNLF", 1)
{
    External (\_SB.PC00.GFX0, DeviceObj)
    Scope (\_SB.PC00.GFX0)
    {
        If (_OSI ("Darwin"))
        {
            Device (PNLF)
            {
                Name (_HID, EisaId ("APP0002"))
                Name (_CID, "backlight")
                Name (_UID, 0x13)
                Name (_STA, 0x0B)
            }
        }
    }
}
