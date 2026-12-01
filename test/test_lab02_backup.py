
import cocotb
from cocotb.clock import Clock
from cocotb.triggers import RisingEdge, FallingEdge, Timer


@cocotb.test()
async def test_fifo(dut):

    dut._log.info("Starting FIFO verification")

    clock = Clock(dut.clk, 10, unit="us")
    cocotb.start_soon(clock.start())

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

    core = dut.user_project.dut

    def status(bit):
        return (int(dut.uio_out.value) >> bit) & 1

    def check_bounds():
        count = int(core.count.value)
        wr_ptr = int(core.wr_ptr.value)
        rd_ptr = int(core.rd_ptr.value)

        assert 0 <= count <= 4, "FIFO occupancy out of range"
        assert 0 <= wr_ptr < 4, "Write pointer out of range"
        assert 0 <= rd_ptr < 4, "Read pointer out of range"

    async def cycle(data=0, wr=0, rd=0, clear=0):
        await FallingEdge(dut.clk)

        dut.ui_in.value = data
        dut.uio_in.value = (wr << 3) | (rd << 4) | (clear << 5)

        await RisingEdge(dut.clk)
        await Timer(1, unit="ns")

        check_bounds()

    async def check_read(expected):
        await cycle(rd=1)

        assert status(2) == 1, "Valid flag failed"
        assert int(dut.uo_out.value) == expected, (
            f"Expected {expected:02X}, "
            f"got {int(dut.uo_out.value):02X}"
        )

    dut._log.info("Checking reset")

    assert status(1) == 1, "Empty flag failed after reset"
    assert status(0) == 0, "Full flag failed after reset"
    assert status(2) == 0, "Valid should be zero after reset"
    assert status(6) == 0, "Error should be zero after reset"
    assert int(dut.uo_out.value) == 0, "Output should be zero after reset"
    assert int(dut.uio_oe.value) == 0xC7, "Output enable incorrect"

    check_bounds()

    dut._log.info("Checking FIFO writes and pointer wrap")

    await cycle(0x80, wr=1)
    await cycle(0xFF, wr=1)
    await cycle(0x55, wr=1)

    assert status(7) == 1, "Almost-full failed"

    await cycle(0xAA, wr=1)

    assert status(0) == 1, "Full flag failed"
    assert int(core.count.value) == 4
    assert int(core.wr_ptr.value) == 0, "Write pointer did not wrap"

    dut._log.info("Checking overflow")

    await cycle(0x11, wr=1)
    assert status(6) == 1, "Overflow error failed"

    await cycle(clear=1)
    assert status(6) == 0, "Clear error failed"

    dut._log.info("Checking simultaneous full read/write")

    await cycle(0x33, wr=1, rd=1)

    assert int(dut.uo_out.value) == 0x80
    assert status(0) == 1
    assert int(core.wr_ptr.value) == 1
    assert int(core.rd_ptr.value) == 1
    assert int(core.count.value) == 4

    dut._log.info("Checking FIFO reads and pointer wrap")

    await check_read(0xFF)
    await check_read(0x55)
    await check_read(0xAA)

    assert int(core.rd_ptr.value) == 0, "Read pointer did not wrap"

    await check_read(0x33)

    assert status(1) == 1, "Empty flag failed"
    assert int(core.count.value) == 0

    dut._log.info("Checking underflow")

    await cycle(rd=1)
    assert status(6) == 1, "Underflow error failed"

    await cycle(clear=1)
    assert status(6) == 0, "Clear error failed"

    dut._log.info("Checking simultaneous empty read/write")

    await cycle(0x77, wr=1, rd=1)

    assert status(6) == 1, "Empty simultaneous operation policy failed"
    assert int(core.count.value) == 1

    await check_read(0x77)

    assert status(1) == 1
    assert int(core.count.value) == 0

    check_bounds()

    dut._log.info("PASS: FIFO verification completed")
