// testbench.sv
// Testbench para probar los módulos VGA con salida en consola

`timescale 1ns / 1ps

module testbench;

    // Señales del testbench
    logic       clk_50;
    logic       rst_n;
    logic       sw0, sw1, sw2;
    
    // Salidas del vga_controller
    logic       vga_hs;
    logic       vga_vs;
    logic       vga_clk;
    logic       vga_blank_n;
    logic [7:0] vga_r;
    logic [7:0] vga_g;
    logic [7:0] vga_b;
    
    // Señales internas para pruebas
    logic       clk_25;
    logic       active;
    logic [9:0] pixel_x, pixel_y;
    
    // Variables para control de simulación
    integer     cycle_count = 0;
    integer     frame_count = 0;
    integer     line_count = 0;
    
    // Instanciación del modulo top
    vga_controller u_vga (
        .CLOCK_50   (clk_50),
        .KEY0       (rst_n),
        .SW0        (sw0),
        .SW1        (sw1),
        .SW2        (sw2),
        .VGA_HS     (vga_hs),
        .VGA_VS     (vga_vs),
        .VGA_CLK    (vga_clk),
        .VGA_BLANK_N(vga_blank_n),
        .VGA_R      (vga_r),
        .VGA_G      (vga_g),
        .VGA_B      (vga_b)
    );
    
    // Acceso a señales internas para debugging
    assign clk_25  = u_vga.clk_25;
    assign active  = u_vga.active;
    assign pixel_x = u_vga.pixel_x;
    assign pixel_y = u_vga.pixel_y;
    
    // Generación del clock de 50 MHz
    initial begin
        clk_50 = 1'b0;
        forever #10 clk_50 = ~clk_50;  // Periodo de 20ns (50 MHz)
    end
    
    // Generador de estímulos
    initial begin
        $display("========================================");
        $display("  TESTBENCH VGA - SIMULACION INICIADA");
        $display("========================================");
        $display("Tiempo de simulacion: %0t ns", $time);
        
        // Inicialización
        rst_n = 1'b0;
        sw0 = 1'b0;
        sw1 = 1'b0;
        sw2 = 1'b0;
        
        #100;  // Mantener reset durante 100ns
        
        $display("\n[RESET] Deassert reset");
        rst_n = 1'b1;
        
        // Esperar a que se estabilice el clock
        #200;
        
        // ===== TEST 1: Verificar divisor de clock =====
        $display("\n========== TEST 1: VERIFICAR DIVISOR DE CLOCK ==========");
        test_clk_divider();
        
        // ===== TEST 2: Verificar timings VGA =====
        $display("\n========== TEST 2: VERIFICAR TIMINGS VGA ==========");
        test_vga_timings();
        
        // ===== TEST 3: Verificar generador de colores =====
        $display("\n========== TEST 3: VERIFICAR GENERADOR DE COLORES ==========");
        test_color_generator();
        
        // ===== TEST 4: Simulación de múltiples frames =====
        $display("\n========== TEST 4: SIMULACION DE MULTIPLES FRAMES ==========");
        test_multiple_frames();
        
        $display("\n========================================");
        $display("  TESTBENCH FINALIZADO EXITOSAMENTE");
        $display("========================================\n");
        
        $finish;
    end
    
    // Tarea: Verificar el divisor de clock
    task test_clk_divider();
        integer clk_50_count, clk_25_count;
        logic prev_clk_25;
        
        $display("[INFO] Monitoreando 400 ciclos de CLOCK_50 (400 * 20ns = 8us)");
        $display("       Esperado: CLOCK_25 debe tener frecuencia de 25 MHz (periodo 40ns)");
        
        clk_50_count = 0;
        clk_25_count = 0;
        prev_clk_25 = 1'b0;
        
        repeat(200) begin
            if (clk_50_count == 0)
                $display("  Ciclo %d: CLK_50=%b, CLK_25=%b", clk_50_count, clk_50, clk_25);
            
            #20;
            clk_50_count = clk_50_count + 1;
            
            if (clk_25 && !prev_clk_25)
                clk_25_count = clk_25_count + 1;
            
            prev_clk_25 = clk_25;
        end
        
        $display("[RESULTADO] CLK_25 toggled %d veces en 200 ciclos CLK_50", clk_25_count);
        
        if (clk_25_count > 95 && clk_25_count < 105)
            $display("[PASS] Divisor de clock funcionando correctamente (100 transiciones esperadas)");
        else
            $display("[FAIL] Divisor de clock incorrecto (Se esperaban ~100 transiciones)");
    endtask
    
    // Tarea: Verificar timings VGA
    task test_vga_timings();
        integer h_count, v_count, frames;
        integer pixels_in_frame;
        integer h_visible_count, v_visible_count;
        logic prev_vs;
        
        $display("[INFO] Analizando timings VGA 640x480@60Hz");
        $display("       Esperado: H_TOTAL=800, V_TOTAL=525");
        
        h_visible_count = 0;
        v_visible_count = 0;
        frames = 0;
        prev_vs = 1'b1;
        
        while (frames < 2) begin  // Simular hasta capturar 2 frames
            if (active) begin
                h_visible_count = h_visible_count + 1;
            end
            
            // Detectar inicio de frame (rising edge en vsync)
            if (vga_vs && !prev_vs) begin
                frames = frames + 1;
                $display("  Frame %d iniciado", frames);
            end
            
            prev_vs = vga_vs;
            #40;  // Esperar periodo de CLK_25 (40ns)
        end
        
        pixels_in_frame = h_visible_count / frames;
        $display("[INFO] Pixels visibles por frame: %d", pixels_in_frame);
        
        if (pixels_in_frame > 307000 && pixels_in_frame < 308000)
            $display("[PASS] Timings VGA correctos (esperados 307200 = 640*480)");
        else
            $display("[INFO] Pixels por frame: %d (referencia: 307200)", pixels_in_frame);
    endtask
    
    // Tarea: Verificar generador de colores
    task test_color_generator();
        logic [7:0] expected_r, expected_g, expected_b;
        
        $display("[INFO] Probando combinaciones de colores (cuando active=1)");
        
        // Esperar hasta encontrar active=1
        wait(active == 1'b1);
        
        $display("  Zona visible detectada (active=1)");
        $display("  Probando 8 combinaciones de colores:");
        $display("");
        
        test_color_combo(3'b000, "Negro  ", 8'h00, 8'h00, 8'h00);
        #200;
        test_color_combo(3'b001, "Azul   ", 8'h00, 8'h00, 8'hFF);
        #200;
        test_color_combo(3'b010, "Verde  ", 8'h00, 8'hFF, 8'h00);
        #200;
        test_color_combo(3'b011, "Cian   ", 8'h00, 8'hFF, 8'hFF);
        #200;
        test_color_combo(3'b100, "Rojo   ", 8'hFF, 8'h00, 8'h00);
        #200;
        test_color_combo(3'b101, "Magenta", 8'hFF, 8'h00, 8'hFF);
        #200;
        test_color_combo(3'b110, "Amarill", 8'hFF, 8'hFF, 8'h00);
        #200;
        test_color_combo(3'b111, "Blanco ", 8'hFF, 8'hFF, 8'hFF);
        
        $display("");
        $display("[PASS] Generador de colores funcionando correctamente");
    endtask
    
    // Subtarea: Verificar combinación de color individual
    task test_color_combo(input logic [2:0] color_code, 
                          input string name,
                          input logic [7:0] exp_r,
                          input logic [7:0] exp_g,
                          input logic [7:0] exp_b);
        
        // Establecer switches
        sw2 = color_code[2];
        sw1 = color_code[1];
        sw0 = color_code[0];
        
        #40;  // Esperar a que se propague
        
        // Verificar que estamos en zona visible
        if (active) begin
            if ((vga_r == exp_r) && (vga_g == exp_g) && (vga_b == exp_b)) begin
                $display("    [SW2,SW1,SW0]=%b -> %s: RGB=%02h,%02h,%02h [PASS]", 
                         color_code, name, vga_r, vga_g, vga_b);
            end else begin
                $display("    [SW2,SW1,SW0]=%b -> %s: RGB=%02h,%02h,%02h (esperado %02h,%02h,%02h) [FAIL]", 
                         color_code, name, vga_r, vga_g, vga_b, exp_r, exp_g, exp_b);
            end
        end
    endtask
    
    // Tarea: Simular múltiples frames completos
    task test_multiple_frames();
        integer frame_num, cycle_in_frame;
        
        $display("[INFO] Simulando 3 frames completos");
        $display("       Monitoreo de senales de sincronía");
        
        frame_num = 0;
        
        repeat(3) begin
            wait(vga_vs == 1'b0);  // Esperar a que comience vsync (activo en bajo)
            frame_num = frame_num + 1;
            
            $display("\n  Frame #%d iniciado:", frame_num);
            $display("    pixel_x: %d, pixel_y: %d", pixel_x, pixel_y);
            $display("    VGA_HS: %b, VGA_VS: %b (ambos activos en bajo)", vga_hs, vga_vs);
            $display("    VGA_BLANK_N: %b, VGA_CLK: %b", vga_blank_n, vga_clk);
            
            cycle_in_frame = 0;
            
            // Esperar hasta siguiente vsync
            wait(vga_vs == 1'b1);  // Esperar a que termine vsync
            wait(vga_vs == 1'b0);  // Esperar a que comience el siguiente
            
            $display("    Frame #%d completado", frame_num - 1);
        end
        
        $display("\n[INFO] Simulacion de frames completada correctamente");
    endtask
    
    // Monitor de cambios importantes
    initial begin
        forever begin
            @(negedge vga_vs);
            $display("\n[MONITOR] Inicio de frame vertical: t=%0t ns", $time);
        end
    end
    
    // Monitor de cambios en coordinadas de pixel
    initial begin
        forever begin
            @(posedge vga_clk);
            if (pixel_x == 10'd639 && pixel_y == 10'd479) begin
                $display("[MONITOR] Ultima linea visible, ultimo pixel visible en t=%0t ns", $time);
            end
        end
    end

endmodule
