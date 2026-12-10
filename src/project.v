/*
 * Copyright (c) 2024 Uri Shaked
 * SPDX-License-Identifier: Apache-2.0
 */

`default_nettype none

module tt_um_skflahflame_scenery(
  input  wire [7:0] ui_in,    // Dedicated inputs
  output wire [7:0] uo_out,   // Dedicated outputs
  input  wire [7:0] uio_in,   // IOs: Input path
  output wire [7:0] uio_out,  // IOs: Output path
  output wire [7:0] uio_oe,   // IOs: Enable path (active high: 0=input, 1=output)
  input  wire       ena,      // always 1 when the design is powered, so you can ignore it
  input  wire       clk,      // clock
  input  wire       rst_n     // reset_n - low to reset
);

  // VGA signals (640x480 @ 60Hz via hvsync_generator)
  wire       hsync;
  wire       vsync;
  wire       video_active;
  wire [9:0] pix_x;
  wire [9:0] pix_y;

  reg  [1:0] R;
  reg  [1:0] G;
  reg  [1:0] B;

  // TinyVGA PMOD mapping: {hsync, B[0], G[0], R[0], vsync, B[1], G[1], R[1]}
  assign uo_out = {hsync, B[0], G[0], R[0], vsync, B[1], G[1], R[1]};

  // Unused bidirectional IOs set safely as inputs
  assign uio_out = 8'b0000_0000;
  assign uio_oe  = 8'b0000_0000;

  hvsync_generator hvsync_gen(
    .clk(clk),
    .reset(~rst_n),
    .hsync(hsync),
    .vsync(vsync),
    .display_on(video_active),
    .hpos(pix_x),
    .vpos(pix_y)
  );

  // Frame counter advances once per vertical sync (~60 Hz)
  reg [13:0] frame_cnt;
  always @(posedge vsync or negedge rst_n) begin
    if (~rst_n) begin
      frame_cnt <= 14'd0;
    end else begin
      frame_cnt <= frame_cnt + 14'd1;
    end
  end

  // ==========================================
  // 1. SKY, 4 DRIFTING CLOUDS & SUN BEHIND
  // ==========================================
  wire [9:0] cloud_x = pix_x + frame_cnt[10:1];
  wire [6:0] slot_x  = cloud_x[6:0];
  wire       in_cloud_slot = (slot_x >= 7'd24) && (slot_x < 7'd104);
  wire       is_cloud = in_cloud_slot &&
                  (pix_y >= 10'd74) && (pix_y <= 10'd118) &&
                  (((slot_x >= 7'd34 && slot_x < 7'd56) && pix_y >= 10'd60) ||
                   ((slot_x >= 7'd56 && slot_x < 7'd80) && pix_y >= 10'd56) ||
                   (pix_y >= 10'd86));

  // Clear sun in upper sky (sits behind clouds in priority)
  wire [9:0] sun_cx = 10'd470 + {{6{frame_cnt[9]}}, frame_cnt[9:6]};
  wire [9:0] sun_cy = 10'd80;
  wire [9:0] dx_sun = (pix_x > sun_cx) ? (pix_x - sun_cx) : (sun_cx - pix_x);
  wire [9:0] dy_sun = (pix_y > sun_cy) ? (pix_y - sun_cy) : (sun_cy - pix_y);
  wire is_sun = (dx_sun + dy_sun) < 10'd52;

  // Simple 2-band sky gradient
  wire high_sky = (pix_y < 10'd150);

  // ==========================================
  // 2. 2-PEAK MOUNTAIN RANGE IN THE BACK (y < 310)
  // ==========================================
  wire [9:0] peak1_dx = (pix_x > 10'd180) ? (pix_x - 10'd180) : (10'd180 - pix_x);
  wire [9:0] peak2_dx = (pix_x > 10'd440) ? (pix_x - 10'd440) : (10'd440 - pix_x);

  wire [9:0] mtn1_top = 10'd228 + (peak1_dx >> 1);
  wire [9:0] mtn2_top = 10'd220 + (peak2_dx >> 1);

  wire [9:0] mtn_top_y = (mtn1_top < mtn2_top) ? mtn1_top : mtn2_top;
  wire       is_mountain = (pix_y >= mtn_top_y) && (pix_y < 10'd310);

  // ==========================================
  // 3. BIGGER LAND, ROAD, CARS & WALKER (y >= 310)
  // ==========================================
  wire is_road      = (pix_y >= 10'd355) && (pix_y < 10'd415);
  wire is_sidewalk  = (pix_y >= 10'd415) && (pix_y < 10'd428);
  wire is_lane_dash = (pix_y >= 10'd384) && (pix_y <= 10'd386) && (pix_x[5:4] == 2'b00);

  // Car 1: Red car driving right (y: 359..380)
  wire [9:0] car1_x = frame_cnt[9:0] << 1;
  wire is_car1_wheel = ((pix_x >= car1_x + 10'd5  && pix_x < car1_x + 10'd11) ||
                        (pix_x >= car1_x + 10'd25 && pix_x < car1_x + 10'd31)) &&
                       (pix_y >= 10'd376 && pix_y < 10'd380);
  wire is_car1_body  = (((pix_x >= car1_x && pix_x < car1_x + 10'd36) &&
                         (pix_y >= 10'd364 && pix_y < 10'd377)) ||
                        ((pix_x >= car1_x + 10'd8 && pix_x < car1_x + 10'd26) &&
                         (pix_y >= 10'd359 && pix_y < 10'd365)));

  // Car 2: Yellow car driving left (y: 391..413)
  wire [9:0] car2_x = 10'd640 - (frame_cnt[10:1] * 10'd3);
  wire is_car2_wheel = ((pix_x >= car2_x + 10'd6  && pix_x < car2_x + 10'd12) ||
                        (pix_x >= car2_x + 10'd28 && pix_x < car2_x + 10'd34)) &&
                       (pix_y >= 10'd409 && pix_y < 10'd413);
  wire is_car2_body  = (((pix_x >= car2_x && pix_x < car2_x + 10'd40) &&
                         (pix_y >= 10'd396 && pix_y < 10'd410)) ||
                        ((pix_x >= car2_x + 10'd10 && pix_x < car2_x + 10'd28) &&
                         (pix_y >= 10'd391 && pix_y < 10'd397)));

  // Person 1: Walking right along sidewalk (y: 404..426)
  wire       stride = frame_cnt[3];
  wire [9:0] p1_x   = frame_cnt[10:1];
  wire is_p1_head  = (pix_x >= p1_x + 10'd2 && pix_x < p1_x + 10'd6) &&
                     (pix_y >= 10'd404 && pix_y < 10'd409);
  wire is_p1_shirt = ((pix_x >= p1_x + 10'd2 && pix_x < p1_x + 10'd6) &&
                      (pix_y >= 10'd409 && pix_y < 10'd418)) ||
                     ((pix_x >= (stride ? p1_x + 10'd5 : p1_x) &&
                       pix_x <  (stride ? p1_x + 10'd8 : p1_x + 10'd3)) &&
                      (pix_y >= 10'd410 && pix_y < 10'd416));
  wire is_p1_legs  = (((pix_x >= (stride ? p1_x + 10'd1 : p1_x + 10'd5)) &&
                       pix_x <  (stride ? p1_x + 10'd3 : p1_x + 10'd7)) ||
                      ((pix_x >= (stride ? p1_x + 10'd5 : p1_x + 10'd1)) &&
                       pix_x <  (stride ? p1_x + 10'd7 : p1_x + 10'd3))) &&
                     (pix_y >= 10'd418 && pix_y < 10'd426);

  // ==========================================
  // 4. REGISTERED COMPOSITING PRIORITY
  // ==========================================
  always @(posedge clk) begin
    if (~rst_n) begin
      R <= 2'b00; G <= 2'b00; B <= 2'b00;
    end else if (!video_active) begin
      R <= 2'b00; G <= 2'b00; B <= 2'b00;
    end else if (is_p1_head) begin
      R <= 2'b11; G <= 2'b10; B <= 2'b01;
    end else if (is_p1_shirt) begin
      R <= 2'b00; G <= 2'b11; B <= 2'b11;
    end else if (is_p1_legs) begin
      R <= 2'b00; G <= 2'b01; B <= 2'b10;
    end else if (is_car1_wheel || is_car2_wheel) begin
      R <= 2'b00; G <= 2'b00; B <= 2'b00;
    end else if (is_car1_body) begin
      R <= 2'b11; G <= 2'b00; B <= 2'b00;
    end else if (is_car2_body) begin
      R <= 2'b11; G <= 2'b11; B <= 2'b00;
    end else if (is_lane_dash) begin
      R <= 2'b11; G <= 2'b11; B <= 2'b11;
    end else if (is_road) begin
      R <= 2'b01; G <= 2'b01; B <= 2'b01;
    end else if (is_sidewalk) begin
      R <= 2'b10; G <= 2'b10; B <= 2'b10;
    end else if (pix_y >= 10'd310) begin
      R <= 2'b00;
      G <= (pix_y < 10'd355) ? 2'b11 : 2'b10;
      B <= 2'b00;
    end else if (is_mountain) begin
      R <= 2'b10; G <= 2'b01; B <= 2'b10;
    end else if (is_cloud) begin
      R <= 2'b11; G <= 2'b11; B <= 2'b11;
    end else if (is_sun) begin
      R <= 2'b11; G <= 2'b11; B <= 2'b00;
    end else begin
      R <= 2'b00;
      G <= high_sky ? 2'b10 : 2'b01;
      B <= 2'b11;
    end
  end

  // Suppress unused signals warning
  wire _unused_ok = &{ena, ui_in, uio_in, cloud_x[9:7]};

endmodule
