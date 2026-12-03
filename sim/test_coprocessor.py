from pathlib import Path
import os

import cocotb
import numpy as np
from cocotb.clock import Clock
from cocotb.triggers import RisingEdge, Timer


ROOT = Path(__file__).resolve().parents[1]
ARTIFACTS = ROOT / "model" / os.environ.get("GOLDEN_DIR", "artifacts")


async def bus_write(dut, address, value):
    dut.bus_valid.value = 1
    dut.bus_write.value = 1
    dut.bus_addr.value = address
    dut.bus_wdata.value = value & 0xFFFFFFFF
    await RisingEdge(dut.clk)
    dut.bus_valid.value = 0
    dut.bus_write.value = 0
    dut.bus_addr.value = 0
    dut.bus_wdata.value = 0
    await RisingEdge(dut.clk)


async def bus_read(dut, address):
    dut.bus_valid.value = 1
    dut.bus_write.value = 0
    dut.bus_addr.value = address
    await Timer(1, unit="ns")
    value = int(dut.bus_rdata.value)
    dut.bus_valid.value = 0
    dut.bus_addr.value = 0
    await RisingEdge(dut.clk)
    return value


def u32_to_signed(value):
    return value - (1 << 32) if value & (1 << 31) else value


@cocotb.test()
async def test_integer_inference_matches_python(dut):
    cocotb.start_soon(Clock(dut.clk, 10, unit="ns").start())
    dut.rst_n.value = 0
    dut.bus_valid.value = 0
    dut.bus_write.value = 0
    dut.bus_addr.value = 0
    dut.bus_wdata.value = 0
    await Timer(30, unit="ns")
    dut.rst_n.value = 1
    await RisingEdge(dut.clk)

    golden = np.load(ARTIFACTS / "golden.npz")
    w1 = golden["w1_q"].reshape(-1)
    b1 = golden["b1_q"].reshape(-1)
    w2 = golden["w2_q"].reshape(-1)
    b2 = golden["b2_q"].reshape(-1)

    for index, value in enumerate(w1):
        await bus_write(dut, 0x1000 + index, int(value))
    for index, value in enumerate(b1):
        await bus_write(dut, 0x1100 + index * 4, int(value))
    for index, value in enumerate(w2):
        await bus_write(dut, 0x1200 + index, int(value))
    for index, value in enumerate(b2):
        await bus_write(dut, 0x1300 + index * 4, int(value))

    # Exercise every exported test vector so the RTL/Python comparison is
    # exhaustive for the current Phase 1 golden set.
    sample_indices = range(len(golden["y"]))
    for sample_index in sample_indices:
        for feature, value in enumerate(golden["x_q"][sample_index]):
            await bus_write(dut, 0x0100 + feature, int(value))
        await bus_write(dut, 0x0000, 1)

        for _ in range(300):
            await RisingEdge(dut.clk)
            if int(dut.irq.value):
                break
        else:
            raise AssertionError("inference timeout")

        label = await bus_read(dut, 0x0008)
        assert label == int(golden["predicted"][sample_index])
        for class_index, expected in enumerate(golden["logits_q"][sample_index]):
            observed = u32_to_signed(await bus_read(dut, 0x2000 + class_index * 4))
            assert observed == int(expected), (sample_index, class_index, observed, int(expected))

        status = await bus_read(dut, 0x0004)
        assert status & 1 == 0
