package com.vending.entity;

import com.baomidou.mybatisplus.annotation.IdType;
import com.baomidou.mybatisplus.annotation.TableId;
import com.baomidou.mybatisplus.annotation.TableName;
import java.math.BigDecimal;
import java.time.LocalDateTime;
import lombok.Data;

@Data
@TableName("product")
public class Product {

  @TableId(type = IdType.AUTO)
  private Long id;
  private String name;
  private BigDecimal price;
  private String remark;
  private LocalDateTime createTime;
  private LocalDateTime updateTime;
}
