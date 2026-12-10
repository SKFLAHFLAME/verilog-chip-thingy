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

  // Suppress unused signals warning
  wire _unused_ok = &{ena, ui_in, uio_in};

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
  // 1. SKY, SUN & DRIFTING CLOUDS (top to y=309)
  // ==========================================
  wire [9:0] wind_slow = frame_cnt[11:2];
  wire [9:0] wind_fast = frame_cnt[10:1];

  wire [9:0] cloud_x1 = pix_x + wind_fast;
  wire [9:0] cloud_x2 = pix_x + wind_slow;

  wire cloud_band_top = (pix_y >= 10'd60)  && (pix_y <= 10'd115);
  wire cloud_puff_top = (cloud_x1[7:5] == 3'd1 && pix_y >= 10'd46) ||
                        (cloud_x1[7:5] == 3'd3 && pix_y >= 10'd52) ||
                        (cloud_x1[7:5] == 3'd5 && pix_y >= 10'd44);
  wire cloud_top = cloud_band_top && (cloud_x1[6:5] != 2'b11) &&
                   (cloud_puff_top || (pix_y >= 10'd74));

  wire cloud_band_mid = (pix_y >= 10'd170) && (pix_y <= 10'd215);
  wire cloud_puff_mid = (cloud_x2[8:6] == 3'd2 && pix_y >= 10'd156) ||
                        (cloud_x2[8:6] == 3'd4 && pix_y >= 10'd162);
  wire cloud_mid = cloud_band_mid && (cloud_x2[7:6] != 2'b10) &&
                   (cloud_puff_mid || (pix_y >= 10'd182));

  wire is_cloud = cloud_top || cloud_mid;

  // Sun in upper-right sky
  wire [9:0] sun_cx = 10'd510 + {{6{frame_cnt[9]}}, frame_cnt[9:6]};
  wire [9:0] sun_cy = 10'd78;
  wire [9:0] dx_sun = (pix_x > sun_cx) ? (pix_x - sun_cx) : (sun_cx - pix_x);
  wire [9:0] dy_sun = (pix_y > sun_cy) ? (pix_y - sun_cy) : (sun_cy - pix_y);
  wire is_sun = (dx_sun + dy_sun) < 10'd36;

  // Vertical sky gradient (top to y=309)
  reg [1:0] sky_r, sky_g, sky_b;
  always @(*) begin
    if (pix_y < 10'd110) begin
      sky_r = 2'b01;
      sky_g = 2'b10;
      sky_b = 2'b11;
    end else if (pix_y < 10'd210) begin
      sky_r = 2'b00;
      sky_g = 2'b10;
      sky_b = 2'b11;
    end else begin
      sky_r = 2'b00;
      sky_g = 2'b01;
      sky_b = 2'b11;
    end
  end

  // ==========================================
  // 2. MOUNTAIN RANGE IN THE BACK (horizon at y=310)
  // ==========================================
  // Triangular/ridged mountain profile across x=0..639 (peaks reach up to ~y=225)
  wire [9:0] peak1_dx = (pix_x > 10'd130) ? (pix_x - 10'd130) : (10'd130 - pix_x);
  wire [9:0] peak2_dx = (pix_x > 10'd320) ? (pix_x - 10'd320) : (10'd320 - pix_x);
  wire [9:0] peak3_dx = (pix_x > 10'd515) ? (pix_x - 10'd515) : (10'd515 - pix_x);

  // Slope ~0.5x gives broad peaks; ridge jag adds craggy variation
  wire [9:0] ridge_jag = {8'd0, pix_x[4:3]};
  wire [9:0] mtn1_top  = (10'd235 + (peak1_dx >> 1) + ridge_jag < 10'd310) ?
                         (10'd235 + (peak1_dx >> 1) + ridge_jag) : 10'd310;
  wire [9:0] mtn2_top  = (10'd222 + (peak2_dx >> 1) + ridge_jag < 10'd310) ?
                         (10'd222 + (peak2_dx >> 1) + ridge_jag) : 10'd310;
  wire [9:0] mtn3_top  = (10'd242 + (peak3_dx >> 1) + ridge_jag < 10'd310) ?
                         (10'd242 + (peak3_dx >> 1) + ridge_jag) : 10'd310;

  wire [9:0] mtn_top_y = (mtn1_top < mtn2_top) ?
                         ((mtn1_top < mtn3_top) ? mtn1_top : mtn3_top) :
                         ((mtn2_top < mtn3_top) ? mtn2_top : mtn3_top);

  wire is_mountain   = (pix_y >= mtn_top_y) && (pix_y < 10'd310);
  // Snow caps near the highest portions of the peaks
  wire is_snow_cap   = is_mountain && (pix_y < (mtn_top_y + 10'd11)) && (mtn_top_y < 10'd252);
  // Shaded slope on the right side of each peak
  wire is_mtn_shadow = is_mountain && !is_snow_cap &&
                       ((pix_x > 10'd130 && pix_x < 10'd240) ||
                        (pix_x > 10'd320 && pix_x < 10'd435) ||
                        (pix_x > 10'd515));

  // ==========================================
  // 3. BIGGER LAND, ROAD & WALKERS (y=310..479)
  // ==========================================
  wire is_upper_grass = (pix_y >= 10'd310) && (pix_y < 10'd355);
  wire is_road        = (pix_y >= 10'd355) && (pix_y < 10'd415);
  wire is_sidewalk    = (pix_y >= 10'd415) && (pix_y < 10'd428);
  wire is_lower_grass = (pix_y >= 10'd428);

  wire is_lane_dash = (pix_y >= 10'd383) && (pix_y <= 10'd386) && (pix_x[5:4] == 2'b00);

  // --- Car 1: Red car driving right (y: 359..380) ---
  wire [9:0] car1_x = (frame_cnt[9:0] * 10'd2);
  wire       car1_body = (pix_x >= car1_x) && (pix_x < car1_x + 10'd36) &&
                         (pix_y >= 10'd364) && (pix_y < 10'd377);
  wire       car1_roof = (pix_x >= car1_x + 10'd8) && (pix_x < car1_x + 10'd26) &&
                         (pix_y >= 10'd359) && (pix_y < 10'd365);
  wire       car1_wheel_l = (pix_x >= car1_x + 10'd5)  && (pix_x < car1_x + 10'd11) &&
                            (pix_y >= 10'd376) && (pix_y < 10'd380);
  wire       car1_wheel_r = (pix_x >= car1_x + 10'd25) && (pix_x < car1_x + 10'd31) &&
                            (pix_y >= 10'd376) && (pix_y < 10'd380);
  wire is_car1_wheel = car1_wheel_l || car1_wheel_r;
  wire is_car1_body  = car1_body || car1_roof;

  // --- Car 2: Yellow car driving left (y: 391..413) ---
  wire [9:0] car2_x = 10'd640 - (frame_cnt[10:1] * 10'd3);
  wire       car2_body = (pix_x >= car2_x) && (pix_x < car2_x + 10'd40) &&
                         (pix_y >= 10'd396) && (pix_y < 10'd410);
  wire       car2_roof = (pix_x >= car2_x + 10'd10) && (pix_x < car2_x + 10'd28) &&
                         (pix_y >= 10'd391) && (pix_y < 10'd397);
  wire       car2_wheel_l = (pix_x >= car2_x + 10'd6)  && (pix_x < car2_x + 10'd12) &&
                            (pix_y >= 10'd409) && (pix_y < 10'd413);
  wire       car2_wheel_r = (pix_x >= car2_x + 10'd28) && (pix_x < car2_x + 10'd34) &&
                            (pix_y >= 10'd409) && (pix_y < 10'd413);
  wire is_car2_wheel = car2_wheel_l || car2_wheel_r;
  wire is_car2_body  = car2_body || car2_roof;

  // --- Person 1: Walking right along sidewalk (feet around y=426) ---
  wire [9:0] p1_x = frame_cnt[10:1];
  wire       p1_stride_phase = frame_cnt[3];
  wire [9:0] p1_leg_l_x = p1_stride_phase ? (p1_x + 10'd1) : (p1_x + 10'd5);
  wire [9:0] p1_leg_r_x = p1_stride_phase ? (p1_x + 10'd5) : (p1_x + 10'd1);

  wire p1_head = (pix_x >= p1_x + 10'd2) && (pix_x < p1_x + 10'd6) &&
                 (pix_y >= 10'd404) && (pix_y < 10'd409);
  wire p1_body = (pix_x >= p1_x + 10'd2) && (pix_x < p1_x + 10'd6) &&
                 (pix_y >= 10'd409) && (pix_y < 10'd418);
  wire p1_arm  = (pix_x >= (p1_stride_phase ? (p1_x + 10'd5) : p1_x)) &&
                 (pix_x <  (p1_stride_phase ? (p1_x + 10'd8) : (p1_x + 10'd3))) &&
                 (pix_y >= 10'd410) && (pix_y < 10'd416);
  wire p1_leg1 = (pix_x >= p1_leg_l_x) && (pix_x < p1_leg_l_x + 10'd2) &&
                 (pix_y >= 10'd418) && (pix_y < 10'd426);
  wire p1_leg2 = (pix_x >= p1_leg_r_x) && (pix_x < p1_leg_r_x + 10'd2) &&
                 (pix_y >= 10'd418) && (pix_y < 10'd426);

  wire is_p1_head  = p1_head;
  wire is_p1_shirt = p1_body || p1_arm;
  wire is_p1_legs  = p1_leg1 || p1_leg2;

  // --- Person 2: Walking left in lower lawn (feet around y=458) ---
  wire [9:0] p2_x = 10'd640 - frame_cnt[10:1];
  wire       p2_stride_phase = frame_cnt[3];
  wire [9:0] p2_leg_l_x = p2_stride_phase ? (p2_x + 10'd1) : (p2_x + 10'd5);
  wire [9:0] p2_leg_r_x = p2_stride_phase ? (p2_x + 10'd5) : (p2_x + 10'd1);

  wire p2_head = (pix_x >= p2_x + 10'd2) && (pix_x < p2_x + 10'd6) &&
                 (pix_y >= 10'd436) && (pix_y < 10'd441);
  wire p2_body = (pix_x >= p2_x + 10'd2) && (pix_x < p2_x + 10'd6) &&
                 (pix_y >= 10'd441) && (pix_y < 10'd450);
  wire p2_arm  = (pix_x >= (p2_stride_phase ? p2_x : (p2_x + 10'd5))) &&
                 (pix_x <  (p2_stride_phase ? (p2_x + 10'd3) : (p2_x + 10'd8))) &&
                 (pix_y >= 10'd442) && (pix_y < 10'd448);
  wire p2_leg1 = (pix_x >= p2_leg_l_x) && (pix_x < p2_leg_l_x + 10'd2) &&
                 (pix_y >= 10'd450) && (pix_y < 10'd458);
  wire p2_leg2 = (pix_x >= p2_leg_r_x) && (pix_x < p2_leg_r_x + 10'd2) &&
                 (pix_y >= 10'd450) && (pix_y < 10'd458);

  wire is_p2_head  = p2_head;
  wire is_p2_shirt = p2_body || p2_arm;
  wire is_p2_legs  = p2_leg1 || p2_leg2;

  // ==========================================
  // 4. COMPOSITING PRIORITY (front to back)
  // ==========================================
  always @(*) begin
    if (!video_active) begin
      R = 2'b00;
      G = 2'b00;
      B = 2'b00;
    // Walkers
    end else if (is_p1_head) begin
      R = 2'b11; G = 2'b10; B = 2'b01;
    end else if (is_p1_shirt) begin
      R = 2'b00; G = 2'b11; B = 2'b11;
    end else if (is_p1_legs) begin
      R = 2'b00; G = 2'b01; B = 2'b10;
    end else if (is_p2_head) begin
      R = 2'b11; G = 2'b10; B = 2'b01;
    end else if (is_p2_shirt) begin
      R = 2'b11; G = 2'b00; B = 2'b10;
    end else if (is_p2_legs) begin
      R = 2'b00; G = 2'b00; B = 2'b01;
    // Cars
    end else if (is_car1_wheel || is_car2_wheel) begin
      R = 2'b00; G = 2'b00; B = 2'b00;
    end else if (is_car1_body) begin
      R = 2'b11; G = 2'b00; B = 2'b00;
    end else if (is_car2_body) begin
      R = 2'b11; G = 2'b11; B = 2'b00;
    // Road, sidewalk & land layers
    end else if (is_lane_dash) begin
      R = 2'b11; G = 2'b11; B = 2'b11;
    end else if (is_road) begin
      R = 2'b01; G = 2'b01; B = 2'b01;
    end else if (is_sidewalk) begin
      R = 2'b10; G = 2'b10; B = 2'b10;
    end else if (is_upper_grass) begin
      R = 2'b00; G = 2'b11; B = 2'b00;
    end else if (is_lower_grass) begin
      R = 2'b00; G = 2'b10; B = 2'b00;
    // Background mountains (behind land, in front of sky)
    end else if (is_snow_cap) begin
      R = 2'b11; G = 2'b11; B = 2'b11;
    end else if (is_mtn_shadow) begin
      R = 2'b01; G = 2'b00; B = 2'b10;
    end else if (is_mountain) begin
      R = 2'b10; G = 2'b01; B = 2'b10;
    // Sky, clouds & sun
    end else if (is_cloud) begin
      R = 2'b11; G = 2'b11; B = 2'b11;
    end else if (is_sun) begin
      R = 2'b11; G = 2'b11; B = 2'b00;
    end else begin
      R = sky_r; G = sky_g; B = sky_b;
    end
  end

endmodule
