package com.vending.dto;

import java.math.BigDecimal;
import lombok.Data;

@Data
public class PriceUpdateReq {
  private BigDecimal price;
}
