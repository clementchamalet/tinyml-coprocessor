from pathlib import Path
import os

import cocotb
import numpy as np
from cocotb.clock import Clock
from cocotb.triggers import RisingEdge, Timer


ROOT = Path(__file__).resolve().parents[1]
ARTIFACTS = ROOT / "model" / os.environ.get("GOLDEN_DIR", "artifacts_compact")


async def spi_byte(dut, value):
    received = 0
    for bit in range(7, -1, -1):
        dut.spi_mosi.value = (value >> bit) & 1
        await Timer(500, unit="ns")
        dut.spi_sck.value = 1
        await Timer(100, unit="ns")
        received = (received << 1) | int(dut.spi_miso.value)
        await Timer(400, unit="ns")
        dut.spi_sck.value = 0
        await Timer(500, unit="ns")
    return received


async def spi_write32(dut, address, value):
    dut.spi_cs_n.value = 0
    await Timer(100, unit="ns")
    await spi_byte(dut, 0x01)
    await spi_byte(dut, (address >> 8) & 0xFF)
    await spi_byte(dut, address & 0xFF)
    for shift in (24, 16, 8, 0):
        await spi_byte(dut, (value >> shift) & 0xFF)
    dut.spi_cs_n.value = 1
    await Timer(200, unit="ns")


async def spi_read32(dut, address):
    dut.spi_cs_n.value = 0
    await Timer(100, unit="ns")
    await spi_byte(dut, 0x02)
    await spi_byte(dut, (address >> 8) & 0xFF)
    await spi_byte(dut, address & 0xFF)
    value = 0
    for _ in range(4):
        value = (value << 8) | await spi_byte(dut, 0)
    dut.spi_cs_n.value = 1
    await Timer(200, unit="ns")
    return value


@cocotb.test()
async def test_spi_transaction_and_irq(dut):
    cocotb.start_soon(Clock(dut.clk, 10, unit="ns").start())
    dut.rst_n.value = 0
    dut.spi_sck.value = 0
    dut.spi_cs_n.value = 1
    dut.spi_mosi.value = 0
    await Timer(100, unit="ns")
    dut.rst_n.value = 1
    await RisingEdge(dut.clk)

    golden = np.load(ARTIFACTS / "golden.npz")
    for index, value in enumerate(golden["w1_q"].reshape(-1)):
        await spi_write32(dut, 0x1000 + index, int(value) & 0xFF)
    for index, value in enumerate(golden["b1_q"].reshape(-1)):
        await spi_write32(dut, 0x1100 + index * 4, int(value) & 0xFFFFFFFF)
    for index, value in enumerate(golden["w2_q"].reshape(-1)):
        await spi_write32(dut, 0x1200 + index, int(value) & 0xFF)
    for index, value in enumerate(golden["b2_q"].reshape(-1)):
        await spi_write32(dut, 0x1300 + index * 4, int(value) & 0xFFFFFFFF)
    for index, value in enumerate(golden["x_q"][0]):
        await spi_write32(dut, 0x0100 + index, int(value) & 0xFF)

    await spi_write32(dut, 0x0000, 1)
    for _ in range(2000):
        await Timer(100, unit="ns")
        if int(dut.irq.value):
            break
    else:
        raise AssertionError("latched SPI IRQ timeout")

    label = await spi_read32(dut, 0x0008)
    assert label == int(golden["predicted"][0])
