# Controlador VGA 640×480 @ 60 Hz en FPGA Cyclone V
## Documentación del proyecto

---

## Tabla de contenidos

1. [Estructura del proyecto](#1-estructura-del-proyecto)
2. [Introducción: cómo funciona VGA](#2-introducción-cómo-funciona-vga)
   - 2.1 Origen y naturaleza de la señal
   - 2.2 El barrido raster
   - 2.3 Zonas de un frame: porches y pulsos de sincronía
   - 2.4 Por qué se necesita un pixel clock específico
   - 2.5 Polaridad de las señales de sincronía
3. [Arquitectura del sistema](#3-arquitectura-del-sistema)
4. [Módulo: clk_divider](#4-módulo-clk_divider)
5. [Módulo: vga_sync](#5-módulo-vga_sync)
6. [Módulo: color_generator](#6-módulo-color_generator)
7. [Módulo: vga_controller (top)](#7-módulo-vga_controller-top)
8. [Fuentes y referencias](#8-fuentes-y-referencias)

---

## 1. Estructura del proyecto

```
vga_project/
└── rtl/
    ├── clk_divider.sv       Divisor de clock (50 MHz → 25 MHz)
    ├── vga_sync.sv          Timing y sincronía VGA
    ├── color_generator.sv   Generación de color RGB desde switches
    └── vga_controller.sv    Top module — integra los tres anteriores
```

Cada módulo puede sintetizarse y simularse de forma independiente. El top module (`vga_controller.sv`) solo contiene instanciaciones y conexiones de señales; no tiene lógica propia.

---

## 2. Introducción: cómo funciona VGA

### 2.1 Origen y naturaleza de la señal

VGA (*Video Graphics Array*) es un estándar de video analógico introducido por IBM en 1987 junto con la línea PS/2. Aunque la señal RGB que llega al monitor es analógica (niveles de voltaje continuos entre 0 V y 0.7 V por canal), el protocolo de sincronización que la acompaña es completamente digital: dos señales lógicas TTL —HSYNC y VSYNC— le indican al monitor cuándo comienza cada línea y cada frame.

El conector estándar es el DB-15 de 15 pines en tres filas. Los pines relevantes para este proyecto son:

| Pin | Señal | Descripción |
|-----|-------|-------------|
| 1 | RED | Canal rojo (0–0.7 V analógico) |
| 2 | GREEN | Canal verde (0–0.7 V analógico) |
| 3 | BLUE | Canal azul (0–0.7 V analógico) |
| 13 | HSYNC | Sincronía horizontal (digital TTL) |
| 14 | VSYNC | Sincronía vertical (digital TTL) |

Las FPGAs generan señales digitales (0 V / 3.3 V). Para conectarlas directamente al VGA se suele usar una red resistiva (R-2R ladder DAC) o un DAC externo como el ADV7123 presente en muchas placas de desarrollo. En ambos casos, la lógica del controlador VGA —que es lo que implementa este proyecto— es la misma.

### 2.2 El barrido raster

El principio de funcionamiento de VGA proviene de los monitores CRT (*Cathode Ray Tube*), donde un haz de electrones recorre la pantalla de izquierda a derecha y de arriba a abajo, actualizando cada punto (pixel) con la intensidad de luz correspondiente. Este recorrido se denomina **barrido raster**.

Aunque los monitores modernos son LCD y no tienen haz de electrones, conservan el mismo protocolo de sincronización por compatibilidad. Desde el punto de vista del controlador en la FPGA, el proceso es idéntico: se generan contadores que avanzan pixel a pixel y línea a línea, y con ellos se producen las señales de control que el monitor espera.

```
Frame completo (525 líneas × 800 pixels por línea)

Línea 0:   ← → → → → → → → → → → → → (800 ciclos de pixel clock)
Línea 1:   ← → → → → → → → → → → → →
...
Línea 479: ← → → → → → → → → → → → →   ← últimas líneas visibles
Línea 480:                                ← front porch vertical
...
Línea 524: → → → → → → → → → → → → →   ← back porch vertical
           ↑ nuevo frame
```

En cada línea, los primeros 640 ciclos corresponden a pixels visibles; los 160 ciclos restantes son el área de borrador (porches y pulso de sincronía), durante la cual el RGB debe ser cero.

### 2.3 Zonas de un frame: porches y pulsos de sincronía

Cada línea horizontal y cada frame vertical se dividen en cuatro zonas. Los nombres provienen de la era CRT, donde el haz de electrones necesitaba tiempo para apagarse, regresar al inicio de la línea siguiente y reactivarse.

**Timing horizontal** (una línea = 800 ciclos de pixel clock a 25 MHz):

```
|← 640 →|← 16 →|← 96 →|← 48 →|
  visible  front   sync   back
           porch  pulse  porch
 RGB activo │     │▓▓▓▓▓│      │
 hsync:  ───────────┘     └──────  (activo en LOW)
```

| Zona | Duración | Descripción |
|------|----------|-------------|
| Área visible | 640 pixels | RGB con datos reales |
| Front porch | 16 pixels | RGB = 0, antes del pulso |
| Sync pulse | 96 pixels | RGB = 0, HSYNC = LOW |
| Back porch | 48 pixels | RGB = 0, después del pulso |
| **Total** | **800 pixels** | |

**Timing vertical** (un frame = 525 líneas):

| Zona | Duración | Descripción |
|------|----------|-------------|
| Área visible | 480 líneas | Líneas con pixels válidos |
| Front porch | 10 líneas | Antes del pulso vertical |
| Sync pulse | 2 líneas | VSYNC = LOW |
| Back porch | 33 líneas | Después del pulso vertical |
| **Total** | **525 líneas** | |

La frecuencia resultante se puede verificar:

```
Pixel clock = 25 MHz
Duración de una línea = 800 / 25,000,000 = 32 µs  →  31.25 kHz
Duración de un frame  = 525 × 32 µs = 16.8 ms     →  59.52 Hz ≈ 60 Hz
```

Los monitores VGA modernos son tolerantes a pequeñas desviaciones de la frecuencia teórica exacta (25.175 MHz); aceptan sin problema el pixel clock de 25 MHz generado dividiendo el oscilador de 50 MHz de la placa.

### 2.4 Por qué se necesita un pixel clock específico

Cada ciclo del pixel clock "consume" un pixel. Si el clock es demasiado rápido, los contadores avanzan antes de que el monitor pueda leer cada pixel. Si es demasiado lento, la frecuencia de refresco cae por debajo de 60 Hz y la imagen puede parpadear o el monitor puede no reconocer la señal.

El estándar VESA DMT (*Discrete Monitor Timings*) para 640×480 @ 60 Hz especifica 25.175 MHz como pixel clock nominal. La aproximación práctica de 25 MHz produce una frecuencia de frame de 59.52 Hz, diferencia imperceptible para cualquier monitor.

### 2.5 Polaridad de las señales de sincronía

Para el modo 640×480 @ 60 Hz, tanto HSYNC como VSYNC son **activos en bajo** (negative polarity). Esto significa:

- El estado normal (inactivo) de ambas señales es **HIGH (1 lógico)**.
- El pulso de sincronía es un **flanco de bajada seguido de un flanco de subida**.

Esta polaridad es parte del estándar y los monitores la usan para identificar el modo de video. Invertir la polaridad puede resultar en imagen centrada incorrectamente o en que el monitor no detecte la señal.

---

## 3. Arquitectura del sistema

El diseño se divide en cuatro módulos con responsabilidades claramente separadas:

```
CLOCK_50 ──► [ clk_divider ] ──► clk_25 ──────────────────────┐
KEY0     ──────────────────────────────────────────────────┐   │
                                                           │   ▼
                                                           └►[ vga_sync ]──► VGA_HS
                                                                         ──► VGA_VS
                                                                         ──► active
                                                                         ──► pixel_x
                                                                         ──► pixel_y
                                                                              │
SW0 ─────────────────────────────────────────────────────────────────────►   │
SW1 ─────────────────────────────────────────────────────────────────────► [ color_generator ]
SW2 ─────────────────────────────────────────────────────────────────────►   │
                                                              active ────►   │
                                                                             ▼
                                                                        VGA_R / VGA_G / VGA_B

[ vga_controller ] es el top module que instancia y conecta los tres anteriores.
```

El flujo de datos es unidireccional: el divisor alimenta el pixel clock, el módulo de sync produce las coordenadas y la señal `active`, y el generador de color usa `active` para decidir si enviar el color del switch o negro.

---

## 4. Módulo: `clk_divider`

**Archivo:** `rtl/clk_divider.sv`

### Función

Genera el pixel clock de 25 MHz a partir del oscilador principal de 50 MHz de la FPGA.

### Por qué se necesita

La FPGA Cyclone V en las placas de desarrollo Terasic incluye un oscilador externo de 50 MHz. El pixel clock requerido por VGA 640×480 @ 60 Hz es de aproximadamente 25 MHz — exactamente la mitad. La solución más simple es un **flip-flop T** (toggle): un registro que niega su propio valor en cada flanco de subida del clock de entrada. El resultado es una señal que cambia de estado cada 20 ns, produciendo un período de 40 ns (25 MHz) con duty cycle perfecto del 50%.

### Funcionamiento interno

El bloque `always_ff` se dispara en cada flanco de subida de `CLOCK_50`. Si el reset está activo (`KEY0 = 0`), la salida se fuerza a cero. En cualquier otro caso, la salida se niega a sí misma:

```
clk_25 <= ~clk_25;
```

Este comportamiento es equivalente a un divisor de frecuencia por 2.

### Señales

| Señal | Dirección | Descripción |
|-------|-----------|-------------|
| `CLOCK_50` | Entrada | Clock de 50 MHz del oscilador de la placa |
| `rst_n` | Entrada | Reset asíncrono activo en bajo (conectado a KEY0) |
| `clk_25` | Salida | Pixel clock de 25 MHz |

### Reset asíncrono

El reset es **asíncrono activo en bajo**: actúa inmediatamente al bajar `rst_n`, sin esperar un flanco de clock. Esto garantiza un estado inicial conocido incluso antes de que el pixel clock esté estable. Es la práctica estándar en diseño RTL para Cyclone V.

---

## 5. Módulo: `vga_sync`

**Archivo:** `rtl/vga_sync.sv`

### Función

Es el corazón del controlador VGA. Genera todos los contadores y señales de sincronía que el monitor necesita para mostrar la imagen correctamente.

### Contadores

El módulo mantiene dos contadores de 10 bits internos, `h_count` y `v_count`, que forman un sistema de coordenadas del barrido raster:

- **`h_count`** avanza de 0 a 799 en cada ciclo de `clk_25`. Al llegar a 799 (H\_TOTAL − 1), regresa a 0 en el siguiente ciclo. Representa la posición horizontal dentro de una línea completa (visible + porches + sync).

- **`v_count`** avanza de 0 a 524 en cada vez que `h_count` completa una línea completa (es decir, cuando `h_count == H_TOTAL − 1`). Al llegar a 524 (V\_TOTAL − 1), regresa a 0. Representa la línea actual dentro de un frame completo.

```
h_count: 0 ────────────────────────────────────────► 799 ─► 0
              640 visibles  | 16 |  96  |  48  |
                             FP    sync   BP

v_count avanza en 1 cada vez que h_count completa el ciclo.
```

### Parámetros de timing

Los valores de las cuatro zonas se definen como `localparam` dentro del módulo, siguiendo exactamente el estándar VESA DMT para 640×480 @ 60 Hz:

| Parámetro | Valor | Descripción |
|-----------|-------|-------------|
| `H_VISIBLE` | 640 | Pixels visibles por línea |
| `H_FRONT` | 16 | Front porch horizontal |
| `H_SYNC` | 96 | Duración del pulso HSYNC |
| `H_BACK` | 48 | Back porch horizontal |
| `H_TOTAL` | 800 | Total de pixels por línea |
| `V_VISIBLE` | 480 | Líneas visibles por frame |
| `V_FRONT` | 10 | Front porch vertical |
| `V_SYNC` | 2 | Duración del pulso VSYNC |
| `V_BACK` | 33 | Back porch vertical |
| `V_TOTAL` | 525 | Total de líneas por frame |

### Generación de HSYNC y VSYNC

Los pulsos de sincronía se generan con lógica combinacional usando el operador de negación (`~`) sobre una ventana de comparación:

```
hsync = ~( h_count está dentro del rango del sync pulse )
vsync = ~( v_count está dentro del rango del sync pulse )
```

El rango del pulso HSYNC comienza en `H_VISIBLE + H_FRONT` (= 656) y dura `H_SYNC` ciclos (= 96), terminando en el pixel 751. Fuera de ese rango, `hsync` es HIGH; dentro, es LOW. El mismo principio aplica a VSYNC con las líneas correspondientes.

### Señal `active`

`active` es HIGH cuando **ambos** contadores están dentro de su zona visible:

```
active = (h_count < H_VISIBLE) AND (v_count < V_VISIBLE)
       = (h_count < 640) AND (v_count < 480)
```

Esta señal es el interruptor que habilita o silencia los datos RGB. Es combinacional, por lo que cambia en el mismo ciclo que los contadores alcanzan los límites.

### Coordenadas de pixel

`pixel_x` y `pixel_y` son simplemente los valores de `h_count` y `v_count` expuestos como salidas. Son válidos como coordenadas de pixel solo cuando `active = 1`; fuera de esa zona, sus valores numéricos no corresponden a ningún pixel real en la pantalla.

### Señales

| Señal | Dirección | Descripción |
|-------|-----------|-------------|
| `clk_25` | Entrada | Pixel clock 25 MHz (de `clk_divider`) |
| `rst_n` | Entrada | Reset asíncrono activo en bajo |
| `hsync` | Salida | Sincronía horizontal (activo en LOW) |
| `vsync` | Salida | Sincronía vertical (activo en LOW) |
| `active` | Salida | HIGH dentro del área visible 640×480 |
| `pixel_x` | Salida | Coordenada X actual (0..639 válido) |
| `pixel_y` | Salida | Coordenada Y actual (0..479 válido) |

---

## 6. Módulo: `color_generator`

**Archivo:** `rtl/color_generator.sv`

### Función

Traduce el estado de los tres switches físicos en señales RGB de 8 bits por canal, con la condición de que fuera del área visible se envíe negro obligatoriamente.

### Lógica de color

El módulo tiene un único bloque `always_comb`, garantizando que no hay latencia de registro ni riesgo de latch. La lógica es:

- Si `active = 1` (zona visible): cada canal de salida toma valor `0xFF` si su switch correspondiente está activo, o `0x00` si está inactivo. Con 8 bits y solo dos niveles posibles por canal, se obtienen exactamente 8 colores.
- Si `active = 0` (porches, sync): todos los canales se fuerzan a `0x00` independientemente del estado de los switches.

```
Cuando active = '1':
  VGA_R = SW2 ? 0xFF : 0x00
  VGA_G = SW1 ? 0xFF : 0x00
  VGA_B = SW0 ? 0xFF : 0x00

Cuando active = '0':
  VGA_R = VGA_G = VGA_B = 0x00
```

### Tabla de colores

| SW2 (R) | SW1 (G) | SW0 (B) | Color |
|---------|---------|---------|-------|
| 0 | 0 | 0 | Negro |
| 0 | 0 | 1 | Azul |
| 0 | 1 | 0 | Verde |
| 0 | 1 | 1 | Cian |
| 1 | 0 | 0 | Rojo |
| 1 | 0 | 1 | Magenta |
| 1 | 1 | 0 | Amarillo |
| 1 | 1 | 1 | Blanco |

### Por qué RGB = 0 fuera de la zona activa

Si se envían valores RGB distintos de cero durante los porches o el pulso de sincronía, el monitor puede interpretarlos como datos válidos en posiciones incorrectas, generando franjas o artefactos en los bordes de la imagen. En monitores CRT, enviar señales fuera de zona podía incluso dañar el hardware. La señal `VGA_BLANK_N` del conector VGA (conectada directamente a `active` en el top module) refuerza esta condición: cuando `BLANK_N = 0`, el DAC externo silencia los canales RGB independientemente de los datos que reciba.

### Señales

| Señal | Dirección | Descripción |
|-------|-----------|-------------|
| `active` | Entrada | De `vga_sync`; habilita los datos RGB |
| `SW0` | Entrada | Switch físico — controla canal azul |
| `SW1` | Entrada | Switch físico — controla canal verde |
| `SW2` | Entrada | Switch físico — controla canal rojo |
| `VGA_R` | Salida | Canal rojo (8 bits) |
| `VGA_G` | Salida | Canal verde (8 bits) |
| `VGA_B` | Salida | Canal azul (8 bits) |

---

## 7. Módulo: `vga_controller` (top)

**Archivo:** `rtl/vga_controller.sv`

### Función

Es el módulo de nivel superior (*top module*) del proyecto. Su única responsabilidad es instanciar los tres submódulos y conectar sus señales entre sí y con los pines físicos de la FPGA. No contiene lógica propia.

### Estructura de instanciación

```
vga_controller
├── u_clk_div   : clk_divider      CLOCK_50, KEY0  →  clk_25
├── u_sync      : vga_sync         clk_25, KEY0    →  VGA_HS, VGA_VS, active, pixel_x, pixel_y
└── u_color     : color_generator  active, SW*     →  VGA_R, VGA_G, VGA_B
```

Las señales `clk_25`, `active`, `pixel_x` y `pixel_y` son redes internas (tipo `logic`) declaradas en el top module y usadas exclusivamente para conectar submódulos.

Las asignaciones directas presentes en el top module son:

```
VGA_CLK     = clk_25    // El DAC externo necesita el pixel clock para capturar RGB
VGA_BLANK_N = active    // Silencia el DAC fuera de la zona visible
```

### Pines físicos

| Puerto del top | Pin FPGA (ejemplo DE1-SoC) | Descripción |
|---------------|---------------------------|-------------|
| `CLOCK_50` | PIN_AF14 | Oscilador 50 MHz |
| `KEY0` | PIN_AA14 | Pulsador de reset (activo en bajo) |
| `SW0` | PIN_AB12 | Switch 0 (azul) |
| `SW1` | PIN_AC12 | Switch 1 (verde) |
| `SW2` | PIN_AF9 | Switch 2 (rojo) |
| `VGA_HS` | PIN_AE17 | HSYNC |
| `VGA_VS` | PIN_AD17 | VSYNC |
| `VGA_CLK` | PIN_AH26 | Clock del DAC VGA |
| `VGA_BLANK_N` | PIN_AH22 | Blanking del DAC |
| `VGA_R[7:0]` | Pines del banco VGA | Canal rojo |
| `VGA_G[7:0]` | Pines del banco VGA | Canal verde |
| `VGA_B[7:0]` | Pines del banco VGA | Canal azul |

Los pines exactos dependen de la placa específica y deben verificarse en el *User Manual* de la misma y en el archivo `.qsf` del proyecto de Quartus.

---


## 8. Fuentes y referencias

### Estándar VGA / VESA

- **VESA DMT (Discrete Monitor Timings) Standard, Version 1.0** — Video Electronics Standards Association. Define los timings exactos para cada resolución y frecuencia de refresco, incluyendo 640×480 @ 60 Hz. Disponible en el sitio de VESA: https://vesa.org

- **IBM VGA Technical Reference Manual (1987)** — Documento original de IBM que introdujo el estándar VGA. Define la señalización eléctrica del conector DB-15, niveles de voltaje RGB (0–0.7 V) y parámetros de sincronía.

### Hardware y FPGA

- **Intel/Altera Cyclone V Device Handbook** — Intel Corporation. Describe la arquitectura interna de la FPGA, estándares de I/O soportados y especificaciones eléctricas de los pines. Disponible en: https://www.intel.com/content/www/us/en/programmable/documentation/

- **Terasic DE1-SoC User Manual** — Terasic Technologies. Documenta el esquemático de la placa, los pines asignados al conector VGA y el chip DAC ADV7123 utilizado. Disponible en: https://www.terasic.com.tw

- **Analog Devices ADV7123 Datasheet** — Triple 10-Bit, 240 MHz, Video DAC. Describe el comportamiento de `VGA_BLANK_N` y `VGA_CLK` necesarios para el correcto funcionamiento del DAC externo en muchas placas de desarrollo.

### Diseño digital RTL

- **IEEE Standard 1800-2017 — SystemVerilog** — IEEE. Estándar oficial del lenguaje SystemVerilog, que define la semántica de `always_ff`, `always_comb`, `logic`, y todos los constructos utilizados en este proyecto.

- **"Digital Design and Computer Architecture" — Harris & Harris, 2nd Edition** — Capítulo sobre diseño de controladores VGA con FPGA. Presenta la arquitectura de contadores raster y la generación de señales de sincronía.

- **"FPGA Prototyping by SystemVerilog Examples" — Pong P. Chu** — Wiley, 2011. El capítulo 13 cubre en detalle el diseño de controladores VGA en FPGAs Xilinx/Altera con SystemVerilog, con timings equivalentes a los de este proyecto.

### Recursos en línea

- **TINYVGA.com** — http://tinyvga.com/vga-timing — Tabla de referencia rápida de timings VGA para todas las resoluciones estándar. Muy útil para verificar los parámetros de front porch, sync pulse y back porch.

- **Nandland VGA Tutorial** — https://nandland.com/project-6-vga/ — Tutorial práctico de implementación de controlador VGA en FPGA con explicación paso a paso del barrido raster y la generación de sync.
