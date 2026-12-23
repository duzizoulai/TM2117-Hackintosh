{
    External (_SB_.PC00.I2C1.TPL1, DeviceObj)
    External (_SB_.PC00.I2C1.TPL1.SBFG, BuffObj)
    External (_SB_.PC00.I2C1.TPL1.SBFI, BuffObj)
    External (_SB_.PC00.I2C1.TPL1.XCRS, MethodObj)    // 0 Arguments
    External (_SB_.PC00.I2CM, MethodObj)    // 3 Arguments
    External (TPLM, FieldUnitObj)


    0024: A0 41 08 00 15 5C 2F 04 5F 53 42 5F 50 43 30 30  // .A...\/._SB_PC00
    0034: 49 32 43 31 54 50 4C 31 06 00 15 5C 2F 05 5F 53  // I2C1TPL1...\/._S
    0044: 42 5F 50 43 30 30 49 32 43 31 54 50 4C 31 58 43  // B_PC00I2C1TPL1XC
    0054: 52 53 08 00 15 5C 2F 05 5F 53 42 5F 50 43 30 30  // RS...\/._SB_PC00
    0064: 49 32 43 31 54 50 4C 31 53 42 46 47 03 00 15 5C  // I2C1TPL1SBFG...\
    0074: 2F 05 5F 53 42 5F 50 43 30 30 49 32 43 31 54 50  // /._SB_PC00I2C1TP
    0084: 4C 31 53 42 46 49 03 00 15 5C 2F 03 5F 53 42 5F  // L1SBFI...\/._SB_
    0094: 50 43 30 30 49 32 43 4D 08 03 15 5C 54 50 4C 4D  // PC00I2CM...\TPLM
    00A4: 05 00                                            // ..

    Scope (\_SB.PC00.I2C1.TPL1)
    {

    00A6: 10 42 06 5C 2F 04 5F 53 42 5F 50 43 30 30 49 32  // .B.\/._SB_PC00I2
    00B6: 43 31 54 50 4C 31                                // C1TPL1

        Method (_CRS, 0, Serialized)  // _CRS: Current Resource Settings
        {

    00BC: 14 4C 04 5F 43 52 53 08                          // .L._CRS.

            If (_OSI ("Darwin"))
            {
                Local0 = \_SB.PC00.I2CM (One, 0x5D, 0x00061A80)

    00C4: A0 3F 5F 4F 53 49 0D 44 61 72 77 69 6E 00 70 5C  // .?_OSI.Darwin.p\
    00D4: 2F 03 5F 53 42 5F 50 43 30 30 49 32 43 4D 01 0A  // /._SB_PC00I2CM..
    00E4: 5D 0C 80 1A 06 00 60                             // ].....`

                If ((\TPLM == Zero))
                {

    00EB: A0 10 93 5C 54 50 4C 4D 00                       // ...\TPLM.

                    Return (
    00F4: A4                                               // .

ConcatenateResTemplate (Local0, SBFG))
                }


    00F5: 84 60 53 42 46 47 00                             // .`SBFG.

                Return (
    00FC: A4                                               // .

ConcatenateResTemplate (Local0, SBFI))
            }


    00FD: 84 60 53 42 46 49 00                             // .`SBFI.

            Return (XCRS ())
        }
    }
}



Table Header:
Table Body (Length 0x109)
