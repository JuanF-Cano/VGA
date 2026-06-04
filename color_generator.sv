// color_generator.sv
// Determina el color RGB del pixel actual según los switches de entrada.
// Cuando active='1' (zona visible), aplica el color seleccionado.
// Cuando active='0' (porches / sync), fuerza negro (000) en todos los canales.
//
// Mapa de colores:
//   SW2  SW1  SW0  | Color
//   0    0    0    | Negro
//   0    0    1    | Azul
//   0    1    0    | Verde
//   0    1    1    | Cian
//   1    0    0    | Rojo
//   1    0    1    | Magenta
//   1    1    0    | Amarillo
//   1    1    1    | Blanco

module color_generator (
    input  logic        active,   // '1' cuando el pixel está en la zona visible
    input  logic        SW0,      // Switch azul
    input  logic        SW1,      // Switch verde
    input  logic        SW2,      // Switch rojo
    output logic [7:0]  VGA_R,    // Canal rojo   (8 bits, full intensidad o cero)
    output logic [7:0]  VGA_G,    // Canal verde  (8 bits, full intensidad o cero)
    output logic [7:0]  VGA_B     // Canal azul   (8 bits, full intensidad o cero)
);

    always_comb begin
        if (active) begin
            VGA_R = SW2 ? 8'hFF : 8'h00;
            VGA_G = SW1 ? 8'hFF : 8'h00;
            VGA_B = SW0 ? 8'hFF : 8'h00;
        end else begin
            VGA_R = 8'h00;
            VGA_G = 8'h00;
            VGA_B = 8'h00;
        end
    end

endmodule
