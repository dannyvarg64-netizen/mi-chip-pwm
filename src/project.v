`default_nettype none

module tt_um_pwm_ocp_controller (
    input  wire [7:0] ui_in,    // Entradas dedicadas: Ciclo de trabajo (Duty Cycle 0-255)
    output wire [7:0] uo_out,   // Salidas dedicadas: PWM_H, PWM_L, estado de falla y debug
    input  wire [7:0] uio_in,   // E/S bidireccionales (entrada): [3:0]=DeadTime, [4]=OCP_Trip, [5]=Fault_Reset, [6]=Enable
    output wire [7:0] uio_out,  // E/S bidireccionales (salida)
    output wire [7:0] uio_oe,   // Habilitación de salida bidireccional (0 = entrada)
    input  wire       ena,      // Habilitación del diseño por Tiny Tapeout
    input  wire       clk,      // Reloj del sistema (50 MHz)
    input  wire       rst_n     // Reset activo en bajo
);

    // Configurar todos los pines uio como entradas
    assign uio_out = 8'b0000_0000;
    assign uio_oe  = 8'b0000_0000;

    // Señales de control desde pines externos
    wire [7:0] duty_set    = ui_in[7:0];
    wire [3:0] dead_time   = uio_in[3:0]; // Tiempo muerto en ciclos de reloj (0 a 15 ciclos)
    wire       ocp_sensor  = uio_in[4];   // Entrada desde comparador rápido de corriente (1 = Sobrecorriente)
    wire       fault_rst   = uio_in[5];   // Pulso para limpiar el latch de falla
    wire       pwm_enable  = uio_in[6];   // Habilitación general de potencia (1 = Activo)

    // Registros internos
    reg [7:0] counter;
    reg       ocp_latch;
    reg       pwm_h_reg;
    reg       pwm_l_reg;

    // Lógica de protección hardware (OCP Latch) - Respuesta en 1 ciclo de reloj
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            ocp_latch <= 1'b1; // Arranca protegido por seguridad
        end else if (ocp_sensor) begin
            ocp_latch <= 1'b1; // Disparo inmediato por sobrecorriente
        end else if (fault_rst && !ocp_sensor) begin
            ocp_latch <= 1'b0; // Rearme manual solo si ya no hay falla presente
        end
    end

    // Contador portadora PWM + Generación complementaria con Dead-Time
    wire [8:0] dt_ext = {5'b0, dead_time};
    wire [8:0] cnt_ext = {1'b0, counter};
    wire [8:0] duty_ext = {1'b0, duty_set};

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            counter   <= 8'd0;
            pwm_h_reg <= 1'b0;
            pwm_l_reg <= 1'b0;
        end else if (!ena || !pwm_enable || ocp_latch || ocp_sensor) begin
            // Corte inmediato de potencia ante cualquier falla o deshabilitación
            counter   <= 8'd0;
            pwm_h_reg <= 1'b0;
            pwm_l_reg <= 1'b0;
        end else begin
            counter <= counter + 8'd1;

            // Canal Alto (PWM_H): Activo entre dead_time y (duty - dead_time)
            if ((cnt_ext >= dt_ext) && (cnt_ext + dt_ext < duty_ext) && (duty_ext > (dt_ext << 1)))
                pwm_h_reg <= 1'b1;
            else
                pwm_h_reg <= 1'b0;

            // Canal Bajo (PWM_L): Complementario con margen de tiempo muerto en ambos flancos
            if ((cnt_ext >= duty_ext + dt_ext) && (cnt_ext + dt_ext < 9'd256) && ((9'd256 - duty_ext) > (dt_ext << 1)))
                pwm_l_reg <= 1'b1;
            else
                pwm_l_reg <= 1'b0;
        end
    end

    // Asignación de pines de salida físicos del chip
    assign uo_out[0] = pwm_h_reg;         // Salida Driver Lado Alto (High-Side)
    assign uo_out[1] = pwm_l_reg;         // Salida Driver Lado Bajo (Low-Side)
    assign uo_out[2] = ocp_latch;         // Bandera de Falla Activa (LED / Alarma)
    assign uo_out[3] = pwm_enable & ~ocp_latch; // Indicador Sistema OK Operando
    assign uo_out[7:4] = counter[7:4];    // Bits superiores del contador para monitoreo en analizador lógico

    // Evitar advertencias de señales sin usar en síntesis OpenLane
    wire _unused = &{uio_in[7], 1'b0};

endmodule
