package com.vending.dto;

import java.math.BigDecimal;
import lombok.Data;

@Data
public class ProductCreateReq {
  private String name;
  private BigDecimal price;
  private String remark;
  private Integer stock;
}
