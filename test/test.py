import cocotb
from cocotb.clock import Clock
from cocotb.triggers import ClockCycles


@cocotb.test()
async def test_project(dut):
    dut._log.info("Start PWM + Hardware OCP test")

    # Reloj de 50 MHz (periodo 20 ns)
    clock = Clock(dut.clk, 20, unit="ns")
    cocotb.start_soon(clock.start())

    # Reset inicial
    dut.ena.value = 1
    dut.ui_in.value = 128            # Duty cycle ~50%
    dut.uio_in.value = 0b0000_0010   # Dead-time = 2 ciclos (40 ns), Enable = 0
    dut.rst_n.value = 0
    await ClockCycles(dut.clk, 5)
    dut.rst_n.value = 1
    await ClockCycles(dut.clk, 2)

    # Verificar que arranca protegido (uo_out[2] = OCP_FAULT = 1)
    assert (int(dut.uo_out.value) & 0b0000_0100) != 0

    # Pulso de FAULT_RESET (bit 5) y activar PWM_ENABLE (bit 6)
    dut.uio_in.value = 0b0110_0010
    await ClockCycles(dut.clk, 2)
    dut.uio_in.value = 0b0100_0010
    await ClockCycles(dut.clk, 10)

    # Verificar SYS_OK (bit 3 = 1) y ausencia de falla (bit 2 = 0)
    out_val = int(dut.uo_out.value)
    assert (out_val & 0b0000_1100) == 0b0000_1000

    # Simular disparo por sobrecorriente (OCP_SENSOR bit 4 = 1)
    dut.uio_in.value = 0b0101_0010
    await ClockCycles(dut.clk, 2)

    # Verificar corte inmediato de PWM_H, PWM_L y activacion de OCP_FAULT
    out_fault = int(dut.uo_out.value)
    assert (out_fault & 0b0000_0111) == 0b0000_0100

