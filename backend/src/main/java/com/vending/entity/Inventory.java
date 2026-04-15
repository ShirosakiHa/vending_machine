package com.vending.entity;

import com.baomidou.mybatisplus.annotation.IdType;
import com.baomidou.mybatisplus.annotation.TableId;
import com.baomidou.mybatisplus.annotation.TableName;
import java.time.LocalDateTime;
import lombok.Data;

@Data
@TableName("inventory")
public class Inventory {

  @TableId(type = IdType.AUTO)
  private Long id;
  private Long productId;
  private Integer stock;
  private LocalDateTime updateTime;
}
