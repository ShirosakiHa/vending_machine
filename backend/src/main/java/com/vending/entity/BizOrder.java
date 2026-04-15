package com.vending.entity;

import com.baomidou.mybatisplus.annotation.IdType;
import com.baomidou.mybatisplus.annotation.TableId;
import com.baomidou.mybatisplus.annotation.TableName;
import java.math.BigDecimal;
import java.time.LocalDateTime;
import lombok.Data;

@Data
@TableName("biz_order")
public class BizOrder {

  @TableId(type = IdType.AUTO)
  private Long id;
  private String orderNo;
  /** 与前端/MQTT 幂等键一致，防重复扣款 */
  private String requestId;
  private String cardNo;
  private BigDecimal totalAmount;
  /** 1完成 0取消 */
  private Integer status;
  /** 1已取货 */
  private Integer pickupDone;
  private LocalDateTime createTime;
  private LocalDateTime updateTime;
}
