// vga_controller.sv  —  Top module
// Instancia los tres submódulos y conecta los pines físicos de la FPGA.
//
//   clk_divider      →  genera clk_25 (25 MHz) desde CLOCK_50 (50 MHz)
//   vga_sync         →  genera hsync, vsync, active, pixel_x, pixel_y
//   color_generator  →  produce VGA_R/G/B según switches y señal active

module vga_controller (
    input  logic        CLOCK_50,
    input  logic        KEY0,       // Reset activo en bajo

    input  logic        SW0,        // Azul
    input  logic        SW1,        // Verde
    input  logic        SW2,        // Rojo

    output logic        VGA_HS,
    output logic        VGA_VS,
    output logic        VGA_CLK,
    output logic        VGA_BLANK_N,
    output logic [7:0]  VGA_R,
    output logic [7:0]  VGA_G,
    output logic [7:0]  VGA_B
);

    logic clk_25;
    logic active;
    logic [9:0] pixel_x, pixel_y;

    // --- Divisor de clock: 50 MHz → 25 MHz ---
    clk_divider u_clk_div (
        .CLOCK_50 (CLOCK_50),
        .rst_n    (KEY0),
        .clk_25   (clk_25)
    );

    assign VGA_CLK = clk_25;

    // --- Generador de sincronía VGA ---
    vga_sync u_sync (
        .clk_25  (clk_25),
        .rst_n   (KEY0),
        .hsync   (VGA_HS),
        .vsync   (VGA_VS),
        .active  (active),
        .pixel_x (pixel_x),
        .pixel_y (pixel_y)
    );

    assign VGA_BLANK_N = active;

    // --- Generador de color RGB ---
    color_generator u_color (
        .active (active),
        .SW0    (SW0),
        .SW1    (SW1),
        .SW2    (SW2),
        .VGA_R  (VGA_R),
        .VGA_G  (VGA_G),
        .VGA_B  (VGA_B)
    );

endmodule
