package com.vending.entity;

import com.baomidou.mybatisplus.annotation.IdType;
import com.baomidou.mybatisplus.annotation.TableId;
import com.baomidou.mybatisplus.annotation.TableName;
import java.math.BigDecimal;
import java.time.LocalDateTime;
import lombok.Data;

@Data
@TableName("wallet")
public class Wallet {

  @TableId(type = IdType.AUTO)
  private Long id;
  private String cardNo;
  private String uidHex;
  private BigDecimal balance;
  private String label;
  private LocalDateTime createTime;
  private LocalDateTime updateTime;
}
