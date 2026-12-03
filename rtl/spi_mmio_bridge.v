`default_nettype none

// SPI mode-0 framing bridge for the FPGA demonstration.
// write: 0x01 | addr[15:0] | data[31:0]
// read : 0x02 | addr[15:0] | 32-bit response on MISO
// SCK is sampled in the FPGA clock domain; keep SCK well below clk.
module spi_mmio_bridge (
    input  wire        clk,
    input  wire        rst_n,
    input  wire        spi_sck,
    input  wire        spi_cs_n,
    input  wire        spi_mosi,
    output reg         spi_miso,
    output reg         bus_valid,
    output reg         bus_write,
    output reg  [15:0] bus_addr,
    output reg  [31:0] bus_wdata,
    input  wire [31:0] bus_rdata
);
    localparam [2:0] ST_IDLE = 3'd0;
    localparam [2:0] ST_CMD = 3'd1;
    localparam [2:0] ST_ADDR = 3'd2;
    localparam [2:0] ST_DATA = 3'd3;
    localparam [2:0] ST_READ_WAIT = 3'd4;
    localparam [2:0] ST_READ_SHIFT = 3'd5;
    localparam [2:0] ST_DONE = 3'd6;

    reg sck_meta, sck_sync, sck_prev;
    reg cs_meta, cs_sync, cs_prev;
    reg mosi_meta, mosi_sync;
    reg [2:0] state;
    reg [5:0] bit_count;
    reg [7:0] cmd_shift;
    reg [15:0] addr_shift;
    reg [31:0] data_shift;
    reg [31:0] read_shift;
    reg write_transaction;
    reg [5:0] read_count;

    wire sck_rise = sck_sync && !sck_prev;
    wire sck_fall = !sck_sync && sck_prev;
    wire selected = !cs_sync;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            sck_meta <= 1'b0; sck_sync <= 1'b0; sck_prev <= 1'b0;
            cs_meta <= 1'b1; cs_sync <= 1'b1; cs_prev <= 1'b1;
            mosi_meta <= 1'b0; mosi_sync <= 1'b0;
            state <= ST_IDLE; bit_count <= 6'd0; cmd_shift <= 8'd0;
            addr_shift <= 16'd0; data_shift <= 32'd0; read_shift <= 32'd0;
            write_transaction <= 1'b0; read_count <= 6'd0; spi_miso <= 1'b0;
            bus_valid <= 1'b0; bus_write <= 1'b0;
            bus_addr <= 16'd0; bus_wdata <= 32'd0;
        end else begin
            sck_meta <= spi_sck; sck_sync <= sck_meta; sck_prev <= sck_sync;
            cs_meta <= spi_cs_n; cs_sync <= cs_meta; cs_prev <= cs_sync;
            mosi_meta <= spi_mosi; mosi_sync <= mosi_meta;
            bus_valid <= 1'b0;

            if (!selected && cs_prev) begin
                state <= ST_IDLE; bit_count <= 6'd0; read_count <= 6'd0;
                spi_miso <= 1'b0;
            end else if (selected) begin
                // bus_valid is high for the clock immediately following the
                // final address bit. Capture the read value asynchronously to
                // SCK here so MISO is valid before the next sample edge.
                if ((state == ST_READ_WAIT) && bus_valid) begin
                    read_shift <= bus_rdata;
                    spi_miso <= bus_rdata[31];
                    read_count <= 6'd0;
                    state <= ST_READ_SHIFT;
                end else if (sck_rise) begin
                    case (state)
                        ST_IDLE: begin
                            state <= ST_CMD; bit_count <= 6'd1;
                            cmd_shift <= {7'd0, mosi_sync};
                        end
                        ST_CMD: begin
                            cmd_shift <= {cmd_shift[6:0], mosi_sync};
                            if (bit_count == 6'd7) begin
                                bit_count <= 6'd0;
                                if ({cmd_shift[6:0], mosi_sync} == 8'h01) begin
                                    write_transaction <= 1'b1; state <= ST_ADDR;
                                end else if ({cmd_shift[6:0], mosi_sync} == 8'h02) begin
                                    write_transaction <= 1'b0; state <= ST_ADDR;
                                end else state <= ST_DONE;
                            end else bit_count <= bit_count + 1'b1;
                        end
                        ST_ADDR: begin
                            addr_shift <= {addr_shift[14:0], mosi_sync};
                            if (bit_count == 6'd15) begin
                                bus_addr <= {addr_shift[14:0], mosi_sync};
                                bit_count <= 6'd0;
                                if (write_transaction) state <= ST_DATA;
                                else begin
                                    bus_write <= 1'b0; bus_valid <= 1'b1;
                                    state <= ST_READ_WAIT;
                                end
                            end else bit_count <= bit_count + 1'b1;
                        end
                        ST_DATA: begin
                            data_shift <= {data_shift[30:0], mosi_sync};
                            if (bit_count == 6'd31) begin
                                bus_wdata <= {data_shift[30:0], mosi_sync};
                                bus_write <= 1'b1; bus_valid <= 1'b1;
                                state <= ST_DONE; bit_count <= 6'd0;
                            end else bit_count <= bit_count + 1'b1;
                        end
                        ST_READ_WAIT: begin
                            // Captured in the system-clock branch above.
                        end
                        default: state <= ST_DONE;
                    endcase
                end
                if (sck_fall && (state == ST_READ_SHIFT)) begin
                    if (read_count == 6'd31) begin
                        spi_miso <= 1'b0; state <= ST_DONE;
                    end else begin
                        read_shift <= {read_shift[30:0], 1'b0};
                        spi_miso <= read_shift[30];
                        read_count <= read_count + 1'b1;
                    end
                end
            end else begin
                state <= ST_IDLE; bit_count <= 6'd0; read_count <= 6'd0;
                spi_miso <= 1'b0;
            end
        end
    end
endmodule

`default_nettype wire
