// vga_sync.sv
// Genera las señales de sincronización VGA (640x480 @ 60 Hz):
//   - hsync / vsync  : pulsos de sincronía horizontal y vertical
//   - active         : indicador de zona visible (pixel válido)
//   - pixel_x / pixel_y : coordenadas del pixel actual

module vga_sync (
    input  logic        clk_25,   // Pixel clock (25 MHz)
    input  logic        rst_n,    // Reset asíncrono activo en bajo
    output logic        hsync,    // Sincronía horizontal (activo en LOW)
    output logic        vsync,    // Sincronía vertical   (activo en LOW)
    output logic        active,   // '1' solo dentro del área visible
    output logic [9:0]  pixel_x,  // Coordenada X del pixel actual (0..639)
    output logic [9:0]  pixel_y   // Coordenada Y del pixel actual (0..479)
);

    // ---------------------------------------------------------
    // Timings estándar VGA 640x480 @ 60 Hz
    // Pixel clock: 25.175 MHz (usamos 25 MHz, aceptado por monitores)
    //
    //  Horizontal (pixels):
    //    Visible  = 640
    //    Front porch =  16
    //    Sync pulse  =  96  (activo en LOW)
    //    Back porch  =  48
    //    Total       = 800
    //
    //  Vertical (líneas):
    //    Visible  = 480
    //    Front porch =  10
    //    Sync pulse  =   2  (activo en LOW)
    //    Back porch  =  33
    //    Total       = 525
    // ---------------------------------------------------------

    localparam H_VISIBLE = 640;
    localparam H_FRONT   =  16;
    localparam H_SYNC    =  96;
    localparam H_BACK    =  48;
    localparam H_TOTAL   = 800;

    localparam V_VISIBLE = 480;
    localparam V_FRONT   =  10;
    localparam V_SYNC    =   2;
    localparam V_BACK    =  33;
    localparam V_TOTAL   = 525;

    logic [9:0] h_count, v_count;

    // --- Contador horizontal ---
    always_ff @(posedge clk_25 or negedge rst_n) begin
        if (!rst_n)
            h_count <= 10'd0;
        else if (h_count == H_TOTAL - 1)
            h_count <= 10'd0;
        else
            h_count <= h_count + 10'd1;
    end

    // --- Contador vertical ---
    always_ff @(posedge clk_25 or negedge rst_n) begin
        if (!rst_n)
            v_count <= 10'd0;
        else if (h_count == H_TOTAL - 1) begin
            if (v_count == V_TOTAL - 1)
                v_count <= 10'd0;
            else
                v_count <= v_count + 10'd1;
        end
    end

    // --- Pulsos de sincronía (activos en LOW según estándar VGA 640x480) ---
    assign hsync = ~( (h_count >= H_VISIBLE + H_FRONT) &&
                      (h_count <  H_VISIBLE + H_FRONT + H_SYNC) );

    assign vsync = ~( (v_count >= V_VISIBLE + V_FRONT) &&
                      (v_count <  V_VISIBLE + V_FRONT + V_SYNC) );

    // --- Zona activa de video ---
    assign active  = (h_count < H_VISIBLE) && (v_count < V_VISIBLE);

    // --- Coordenadas del pixel (válidas solo cuando active=1) ---
    assign pixel_x = h_count;
    assign pixel_y = v_count;

endmodule
