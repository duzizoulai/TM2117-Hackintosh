/*
 * Intel ACPI Component Architecture
 * AML/ASL+ Disassembler version 20261217 (64-bit version)
 * Copyright (c) 2000 - 2026 Intel Corporation
 * 
 * Disassembling to symbolic ASL+ operators
 *
 * Disassembly of SSDT-TM2117-TPD0-GPIO.aml
 *
 * Original Table Header:
 *     Signature        "SSDT"
 *     Length           0x000000D5 (213)
 *     Revision         0x02
 *     Checksum         0x1D
 *     OEM ID           "TM2117"
 *     OEM Table ID     "TPD0GPIO"
 *     OEM Revision     0x00000000 (0)
 *     Compiler ID      "INTL"
 *     Compiler Version 0x20261217 (539365911)
 */
DefinitionBlock ("", "SSDT", 2, "TM2117", "TPD0GPIO", 0x00000000)
{
    External (_SB_.PC00.I2C0.TPD0, DeviceObj)
    External (_SB_.PC00.I2C0.TPD0.XCRS, MethodObj)    // 0 Arguments

    Scope (\_SB.PC00.I2C0.TPD0)
    {
        Method (_CRS, 0, NotSerialized)  // _CRS: Current Resource Settings
        {
            If (_OSI ("Darwin"))
            {
                Return (ResourceTemplate ()
                {
                    I2cSerialBusV2 (0x002C, ControllerInitiated, 0x00061A80,
                        AddressingMode7Bit, "\\_SB.PC00.I2C0",
                        0x00, ResourceConsumer, , Exclusive,
                        )
                    GpioInt (Level, ActiveLow, ExclusiveAndWake, PullDefault, 0x0000,
                        "\\_SB.GPI0", 0x00, ResourceConsumer, ,
                        )
                        {   // Pin list
                            0x00C8
                        }
                })
            }

            Return (XCRS ())
        }
    }
}

