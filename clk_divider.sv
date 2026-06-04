// clk_divider.sv
// Divide el CLOCK_50 (50 MHz) a la mitad para obtener 25 MHz,
// que es el pixel clock requerido por el estándar VGA 640x480 @ 60 Hz.

module clk_divider (
    input  logic  CLOCK_50,  // Clock principal de la FPGA (50 MHz)
    input  logic  rst_n,     // Reset asíncrono activo en bajo (KEY0)
    output logic  clk_25     // Pixel clock de salida (25 MHz)
);

    always_ff @(posedge CLOCK_50 or negedge rst_n) begin
        if (!rst_n) clk_25 <= 1'b0;
        else        clk_25 <= ~clk_25;
    end

endmodule
