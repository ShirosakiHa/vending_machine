package com.vending.controller;

import com.vending.common.R;
import com.vending.dto.PurchaseReq;
import com.vending.entity.BizOrder;
import com.vending.service.OrderService;
import java.util.List;
import java.util.Map;
import lombok.RequiredArgsConstructor;
import org.springframework.web.bind.annotation.*;

@RestController
@RequestMapping("/api/order")
@RequiredArgsConstructor
public class OrderController {

  private final OrderService orderService;

  /** 售货：扣款 + 减库存 + 订单 + 消费记录 + MQTT */
  @PostMapping("/purchase")
  public R<Map<String, Object>> purchase(@RequestBody PurchaseReq req) {
    if (req.getCardNo() == null || req.getCardNo().isEmpty()) {
      throw new IllegalArgumentException("cardNo 必填");
    }
    if (req.getProductId() == null || req.getQty() == null || req.getQty() < 1) {
      throw new IllegalArgumentException("productId / qty 无效");
    }
    return R.ok(
        orderService.purchase(
            req.getCardNo(), req.getProductId(), req.getQty(), req.getRequestId()));
  }

  @GetMapping("/list")
  public R<List<BizOrder>> list() {
    return R.ok(orderService.listOrders());
  }

  /** 模拟取货完成 */
  @PostMapping("/{id}/pickup")
  public R<Void> pickup(@PathVariable Long id) {
    orderService.pickup(id);
    return R.ok();
  }
}
