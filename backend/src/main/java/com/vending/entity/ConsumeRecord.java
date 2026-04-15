package com.vending.entity;

import com.baomidou.mybatisplus.annotation.IdType;
import com.baomidou.mybatisplus.annotation.TableId;
import com.baomidou.mybatisplus.annotation.TableName;
import java.math.BigDecimal;
import java.time.LocalDateTime;
import lombok.Data;

@Data
@TableName("consume_record")
public class ConsumeRecord {

  @TableId(type = IdType.AUTO)
  private Long id;
  private Long orderId;
  private String cardNo;
  private Long productId;
  private String productName;
  private Integer qty;
  private BigDecimal unitPrice;
  private BigDecimal total;
  private LocalDateTime createTime;
}
