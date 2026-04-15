package com.vending.dto;

import lombok.Data;

@Data
public class InventoryUpdateReq {
  private Integer stock;
  private String reason;
}
