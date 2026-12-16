module tinyml_kws_accel #(
    parameter DATA_W = 8,
    parameter ACC_W  = 32
)(
    input  wire                     clk,
    input  wire                     rst_n,
    input  wire                     enable,       // Clock-gating / event-driven active flag
    input  wire                     clear_acc,    // Reset accumulator at start of frame/layer
    input  wire signed [31:0]       act_vec,      // 4x INT8 packed activations (MFCC features)
    input  wire signed [31:0]       wt_vec,       // 4x INT8 packed weights
    input  wire signed [ACC_W-1:0]  threshold,    // Keyword detection wake-up threshold
    output reg  signed [ACC_W-1:0]  acc_out,      // Accumulated dot-product output
    output wire                     wake_irq      // Interrupt to wake host MCU on keyword match
);

    // Unpack 4x INT8 activations and weights (4-way SIMD MAC)
    wire signed [DATA_W-1:0] a0 = act_vec[7:0];
    wire signed [DATA_W-1:0] a1 = act_vec[15:8];
    wire signed [DATA_W-1:0] a2 = act_vec[23:16];
    wire signed [DATA_W-1:0] a3 = act_vec[31:24];

    wire signed [DATA_W-1:0] w0 = wt_vec[7:0];
    wire signed [DATA_W-1:0] w1 = wt_vec[15:8];
    wire signed [DATA_W-1:0] w2 = wt_vec[23:16];
    wire signed [DATA_W-1:0] w3 = wt_vec[31:24];

    // 8x8 signed products
    wire signed [15:0] p0 = a0 * w0;
    wire signed [15:0] p1 = a1 * w1;
    wire signed [15:0] p2 = a2 * w2;
    wire signed [15:0] p3 = a3 * w3;

    wire signed [17:0] simd_sum = p0 + p1 + p2 + p3;

    // Clock-gated / enable-gated accumulation register (minimizes dynamic switching)
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            acc_out <= {ACC_W{1'b0}};
        end else if (clear_acc) begin
            acc_out <= {ACC_W{1'b0}};
        end else if (enable) begin
            acc_out <= acc_out + {{(ACC_W-18){simd_sum[17]}}, simd_sum};
        end
    end

    // Assert wake-up interrupt when inference score exceeds keyword threshold
    assign wake_irq = enable && (acc_out >= threshold);

endmodule
