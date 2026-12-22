/*
 * Intel ACPI Component Architecture
 * AML/ASL+ Disassembler version 20210331 (64-bit version)
 * Copyright (c) 2000 - 2021 Intel Corporation
 * 
 * Disassembling to symbolic ASL+ operators
 *
 * Disassembly of SSDT-SBUS-MCHC.aml, Wed Dec  9 19:49:30 2026
 *
 * Original Table Header:
 *     Signature        "SSDT"
 *     Length           0x000000E8 (232)
 *     Revision         0x02
 *     Checksum         0x9C
 *     OEM ID           "CORP"
 *     OEM Table ID     "SBUSMCHC"
 *     OEM Revision     0x00000000 (0)
 *     Compiler ID      "INTL"
 *     Compiler Version 0x20200925 (538970405)
 */
DefinitionBlock ("", "SSDT", 2, "CORP", "SBUSMCHC", 0x00000000)
{
    External (_SB_.PC00, DeviceObj)
    External (_SB_.PC00.MCHC, DeviceObj)
    External (_SB_.PC00.SBUS, DeviceObj)

    If (!CondRefOf (\_SB.PC00.MCHC))
    {
        Scope (\_SB.PC00)
        {
            Device (MCHC)
            {
                Name (_ADR, Zero)  // _ADR: Address
                Method (_STA, 0, NotSerialized)  // _STA: Status
                {
                    If (_OSI ("Darwin"))
                    {
                        Return (0x0F)
                    }
                    Else
                    {
                        Return (Zero)
                    }
                }
            }
        }
    }

    Device (\_SB.PC00.SBUS.BUS0)
    {
        Name (_CID, "smbus")  // _CID: Compatible ID
        Name (_ADR, Zero)  // _ADR: Address
        Method (_STA, 0, NotSerialized)  // _STA: Status
        {
            If (_OSI ("Darwin"))
            {
                Return (0x0F)
            }
            Else
            {
                Return (Zero)
            }
        }
    }
}

