package com.vending.dto;

import java.math.BigDecimal;
import lombok.Data;

@Data
public class RechargeReq {
  private String cardNo;
  private BigDecimal amount;
  /** 与 MQTT / 前端一致，可空 */
  private String requestId;
}
