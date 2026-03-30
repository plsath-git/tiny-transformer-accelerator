// File: stream_if.sv
// Parameterizable streaming interface with valid/ready handshake
// - Supports skid buffering (decouples source/sink timing)
// - Optional frame support (tlast)
// - Parameterizable data width and sideband signals
// - Backpressure-aware

module stream_if #(
    parameter int DATA_WIDTH     = 32,
    parameter int USER_WIDTH     = 8,
    parameter int ID_WIDTH       = 4,
    parameter int KEEP_ENABLE    = 0,
    parameter int KEEP_WIDTH     = (DATA_WIDTH+7)/8,
    parameter int LAST_ENABLE    = 1,
    parameter int ID_ENABLE      = 0,
    parameter int USER_ENABLE    = 1,
    parameter int SKID_BUFFER    = 1,  // 1=skid buffer, 0=simple reg
    parameter int PIPELINE_STAGES= 0
)(
    input  logic                     clk,
    input  logic                     rst_n,

    // Upstream (source) interface
    input  logic [DATA_WIDTH-1:0]    s_data,
    input  logic [KEEP_WIDTH-1:0]    s_keep,
    input  logic                     s_valid,
    output logic                     s_ready,

    input  logic                     s_last,  // optional frame end
    input  logic [USER_WIDTH-1:0]    s_user,  // optional user bits
    input  logic [ID_WIDTH-1:0]      s_id,    // optional stream ID

    // Downstream (sink) interface
    output logic [DATA_WIDTH-1:0]    m_data,
    output logic [KEEP_WIDTH-1:0]    m_keep,
    output logic                     m_valid,
    input  logic                     m_ready,

    output logic                     m_last,
    output logic [USER_WIDTH-1:0]    m_user,
    output logic [ID_WIDTH-1:0]      m_id
);

    // Internal registered versions
    logic [DATA_WIDTH-1:0]    data_reg;
    logic [KEEP_WIDTH-1:0]    keep_reg;
    logic                     valid_reg;
    logic                     last_reg;
    logic [USER_WIDTH-1:0]    user_reg;
    logic [ID_WIDTH-1:0]      id_reg;

    generate
        if (SKID_BUFFER == 1) begin : gen_skid
            // Skid buffer: decouples source/sink completely
            // Source can always see s_ready=1 after first transfer

            // Skid buffer signals (one level deep)
            logic [DATA_WIDTH-1:0]    skid_data;
            logic [KEEP_WIDTH-1:0]    skid_keep;
            logic                     skid_valid;
            logic                     skid_last;
            logic [USER_WIDTH-1:0]    skid_user;
            logic [ID_WIDTH-1:0]      skid_id;

            // Source side: always ready after skid fills once
            assign s_ready = !skid_valid || (skid_valid && valid_reg && m_ready);

            // Skid buffer fill
            always_ff @(posedge clk) begin
                if (s_valid && s_ready) begin
                    skid_data  <= s_data;
                    skid_keep  <= s_keep;
                    skid_valid <= 1'b1;
                    skid_last  <= s_last;
                    skid_user  <= s_user;
                    skid_id    <= s_id;
                end
            end

            // Transfer from skid to output register
            always_ff @(posedge clk) begin
                if (!valid_reg || (valid_reg && m_ready)) begin
                    if (skid_valid) begin
                        data_reg  <= skid_data;
                        keep_reg  <= skid_keep;
                        valid_reg <= 1'b1;
                        last_reg  <= skid_last;
                        user_reg  <= skid_user;
                        id_reg    <= skid_id;
                    end else begin
                        valid_reg <= 1'b0;
                    end
                end
            end

        end else begin : gen_simple
            // Simple registered pipeline (no skid)
            assign s_ready = !valid_reg || (valid_reg && m_ready);

            always_ff @(posedge clk) begin
                if (s_valid && s_ready) begin
                    data_reg  <= s_data;
                    keep_reg  <= s_keep;
                    valid_reg <= 1'b1;
                    last_reg  <= s_last;
                    user_reg  <= s_user;
                    id_reg    <= s_id;
                end else if (m_ready) begin
                    valid_reg <= 1'b0;
                end
            end
        end
    endgenerate

    // Output assignments
    assign m_data  = data_reg;
    assign m_keep  = keep_reg;
    assign m_valid = valid_reg;
    assign m_last  = last_reg;
    assign m_user  = user_reg;
    assign m_id    = id_reg;

endmodule
