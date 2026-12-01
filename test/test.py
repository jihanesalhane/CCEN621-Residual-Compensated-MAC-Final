
import cocotb
from cocotb.clock import Clock
from cocotb.triggers import RisingEdge, FallingEdge, Timer


async def send_packet(dut, opcode, mode=0, flags=4, data=0):
    await FallingEdge(dut.clk)

    dut.ui_in.value = (opcode << 5) | (mode << 3) | flags
    dut.uio_in.value = data

    await RisingEdge(dut.clk)
    await FallingEdge(dut.clk)

    dut.ui_in.value = 0
    dut.uio_in.value = 0


@cocotb.test()
async def test_mac_tiny_tapeout(dut):

    dut._log.info("Starting MAC Tiny Tapeout verification")

    cocotb.start_soon(
        Clock(dut.clk, 10, unit="ns").start()
    )

    dut.ena.value = 1
    dut.ui_in.value = 0
    dut.uio_in.value = 0
    dut.rst_n.value = 0

    await RisingEdge(dut.clk)
    await RisingEdge(dut.clk)
    await FallingEdge(dut.clk)

    dut.rst_n.value = 1

    await RisingEdge(dut.clk)
    await Timer(1, unit="ns")

    # Check reset and bus direction
    assert int(dut.uio_oe.value) == 0
    assert int(dut.uo_out.value) == 0x10

    dut._log.info("PASS: Reset")

    # Load A=3, B=2
    await send_packet(
        dut, opcode=1, mode=0, flags=4, data=0x32
    )

    # Execute using truncation
    await send_packet(
        dut, opcode=2, mode=0, flags=5, data=0
    )

    # Wait for MAC completion
    completed = False

    for _ in range(20):
        await RisingEdge(dut.clk)
        await Timer(1, unit="ns")

        if (int(dut.uo_out.value) >> 1) & 1:
            completed = True
            break

    assert completed, "MAC execution timeout"

    assert ((int(dut.uo_out.value) >> 2) & 1) == 0
    dut._log.info("PASS: MAC execution")

    # Read accumulator byte 0
    await send_packet(
        dut, opcode=3, flags=4, data=0
    )

    await RisingEdge(dut.clk)
    await Timer(1, unit="ns")

    assert int(dut.uio_oe.value) == 0xFF
    assert int(dut.uio_out.value) == 4

    dut._log.info("PASS: Accumulator readback = 4")

    # Release read bus before next transaction
    await FallingEdge(dut.clk)
    dut.ui_in.value = 0
    await RisingEdge(dut.clk)

    # Read residual
    await send_packet(
        dut, opcode=4, flags=4, data=0
    )

    await RisingEdge(dut.clk)
    await Timer(1, unit="ns")

    assert int(dut.uio_oe.value) == 0xFF
    assert int(dut.uio_out.value) == 2

    dut._log.info("PASS: Residual readback = 2")

    # Release bus and clear MAC
    await FallingEdge(dut.clk)
    dut.ui_in.value = 0

    await send_packet(
        dut, opcode=5, flags=4, data=0
    )

    await RisingEdge(dut.clk)
    await Timer(1, unit="ns")

    assert int(dut.uo_out.value) == 0x10, "Ready status incorrect after reset"

    dut._log.info("PASS: MAC clear")

    dut._log.info(
        "ALL MAC TINY TAPEOUT TESTS PASSED"
    )
