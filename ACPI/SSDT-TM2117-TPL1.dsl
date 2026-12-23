/*
 * Intel ACPI Component Architecture
 * AML/ASL+ Disassembler version 20261217 (64-bit version)
 * Copyright (c) 2000 - 2026 Intel Corporation
 * 
 * Disassembling to symbolic ASL+ operators
 *
 * Disassembly of efi-staging/EFI/OC/ACPI/SSDT-TM2117-TPL1.aml
 *
 * Original Table Header:
 *     Signature        "SSDT"
 *     Length           0x00000109 (265)
 *     Revision         0x02
 *     Checksum         0x7A
 *     OEM ID           "XMCC"
 *     OEM Table ID     "TPL1FIX"
 *     OEM Revision     0x00000001 (1)
 *     Compiler ID      "INTL"
 *     Compiler Version 0x20250404 (539296772)
 */
DefinitionBlock ("", "SSDT", 2, "XMCC", "TPL1FIX", 0x00000001)
{
    External (_SB_.PC00.I2C1.TPL1, DeviceObj)
    External (_SB_.PC00.I2C1.TPL1.SBFG, BuffObj)
    External (_SB_.PC00.I2C1.TPL1.SBFI, BuffObj)
    External (_SB_.PC00.I2C1.TPL1.XCRS, MethodObj)    // 0 Arguments
    External (_SB_.PC00.I2CM, MethodObj)    // 3 Arguments
    External (TPLM, FieldUnitObj)

    Scope (\_SB.PC00.I2C1.TPL1)
    {
        Method (_CRS, 0, Serialized)  // _CRS: Current Resource Settings
        {
            If (_OSI ("Darwin"))
            {
                Local0 = \_SB.PC00.I2CM (One, 0x5D, 0x00061A80)
                If ((\TPLM == Zero))
                {
                    Return (ConcatenateResTemplate (Local0, SBFG))
                }

                Return (ConcatenateResTemplate (Local0, SBFI))
            }

            Return (XCRS ())
        }
    }
}

