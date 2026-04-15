package com.vending.dto;

import lombok.Data;

@Data
public class PurchaseReq {
  private String cardNo;
  private Long productId;
  private Integer qty;
  private String requestId;
}
