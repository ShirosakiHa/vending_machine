package com.vending.entity;

import com.baomidou.mybatisplus.annotation.IdType;
import com.baomidou.mybatisplus.annotation.TableId;
import com.baomidou.mybatisplus.annotation.TableName;
import java.math.BigDecimal;
import java.time.LocalDateTime;
import lombok.Data;

@Data
@TableName("recharge_record")
public class RechargeRecord {

  @TableId(type = IdType.AUTO)
  private Long id;
  private String requestId;
  private String cardNo;
  private BigDecimal amount;
  private BigDecimal balanceAfter;
  private LocalDateTime createTime;
}
