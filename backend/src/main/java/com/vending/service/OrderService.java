package com.vending.service;

import com.baomidou.mybatisplus.core.toolkit.Wrappers;
import com.vending.entity.BizOrder;
import com.vending.entity.ConsumeRecord;
import com.vending.entity.Inventory;
import com.vending.entity.Product;
import com.vending.entity.Wallet;
import com.vending.mapper.BizOrderMapper;
import com.vending.mapper.ConsumeRecordMapper;
import com.vending.mapper.InventoryMapper;
import com.vending.mapper.ProductMapper;
import com.vending.mapper.WalletMapper;
import com.vending.mqtt.MqttPublisher;
import com.vending.mqtt.MqttTopics;
import java.math.BigDecimal;
import java.math.RoundingMode;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import org.springframework.context.annotation.Lazy;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

@Service
public class OrderService {

  private final WalletMapper walletMapper;
  private final ProductMapper productMapper;
  private final InventoryMapper inventoryMapper;
  private final BizOrderMapper bizOrderMapper;
  private final ConsumeRecordMapper consumeRecordMapper;
  private final MqttPublisher mqtt;

  public OrderService(
      WalletMapper walletMapper,
      ProductMapper productMapper,
      InventoryMapper inventoryMapper,
      BizOrderMapper bizOrderMapper,
      ConsumeRecordMapper consumeRecordMapper,
      @Lazy MqttPublisher mqtt) {
    this.walletMapper = walletMapper;
    this.productMapper = productMapper;
    this.inventoryMapper = inventoryMapper;
    this.bizOrderMapper = bizOrderMapper;
    this.consumeRecordMapper = consumeRecordMapper;
    this.mqtt = mqtt;
  }

  @Transactional(rollbackFor = Exception.class)
  public Map<String, Object> purchase(String cardNo, Long productId, int qty, String requestId) {
    if (qty < 1) {
      throw new IllegalArgumentException("数量至少为 1");
    }
    if (requestId != null && !requestId.isBlank()) {
      BizOrder existed =
          bizOrderMapper.selectOne(
              Wrappers.<BizOrder>lambdaQuery().eq(BizOrder::getRequestId, requestId));
      if (existed != null) {
        return buildPurchaseResult(existed);
      }
    }

    Wallet w =
        walletMapper.selectOne(
            Wrappers.<Wallet>lambdaQuery().eq(Wallet::getCardNo, cardNo.trim()));
    if (w == null) {
      throw new IllegalArgumentException("请先刷卡开户");
    }
    Product p = productMapper.selectById(productId);
    if (p == null) {
      throw new IllegalArgumentException("商品不存在");
    }
    Inventory inv =
        inventoryMapper.selectOne(
            Wrappers.<Inventory>lambdaQuery().eq(Inventory::getProductId, productId));
    if (inv == null || inv.getStock() < qty) {
      throw new IllegalArgumentException("库存不足");
    }

    BigDecimal total =
        p.getPrice().multiply(BigDecimal.valueOf(qty)).setScale(2, RoundingMode.HALF_UP);
    if (w.getBalance().compareTo(total) < 0) {
      throw new IllegalArgumentException("余额不足");
    }

    w.setBalance(w.getBalance().subtract(total));
    walletMapper.updateById(w);

    inv.setStock(inv.getStock() - qty);
    inventoryMapper.updateById(inv);

    BizOrder order = new BizOrder();
    order.setOrderNo("O" + System.currentTimeMillis());
    order.setRequestId(requestId == null || requestId.isBlank() ? null : requestId);
    order.setCardNo(cardNo.trim());
    order.setTotalAmount(total);
    order.setStatus(1);
    order.setPickupDone(0);
    bizOrderMapper.insert(order);

    ConsumeRecord cr = new ConsumeRecord();
    cr.setOrderId(order.getId());
    cr.setCardNo(order.getCardNo());
    cr.setProductId(productId);
    cr.setProductName(p.getName());
    cr.setQty(qty);
    cr.setUnitPrice(p.getPrice());
    cr.setTotal(total);
    consumeRecordMapper.insert(cr);

    Map<String, Object> biz = new HashMap<>();
    biz.put("type", "consume");
    biz.put("orderId", order.getId());
    biz.put("orderNo", order.getOrderNo());
    biz.put("cardNo", order.getCardNo());
    biz.put("productId", productId);
    biz.put("productName", p.getName());
    biz.put("qty", qty);
    biz.put("amount", total);
    biz.put("balanceAfter", w.getBalance());
    if (requestId != null) {
      biz.put("requestId", requestId);
    }
    mqtt.publish(MqttTopics.BUSINESS_CONSUME, biz);

    Map<String, Object> machine = new HashMap<>();
    machine.put("machineId", "VM-JAVA-01");
    machine.put("orderNo", order.getOrderNo());
    machine.put("cardNo", order.getCardNo());
    machine.put("productId", productId);
    machine.put("productName", p.getName());
    machine.put("qty", qty);
    machine.put("total", total);
    if (requestId != null) {
      machine.put("requestId", requestId);
    }
    mqtt.publish(MqttTopics.MACHINE_CONSUME, machine);

    Map<String, Object> invPayload = new HashMap<>();
    invPayload.put("type", "inventory");
    invPayload.put("productId", productId);
    invPayload.put("productName", p.getName());
    invPayload.put("stock", inv.getStock());
    invPayload.put("delta", -qty);
    invPayload.put("reason", "sale");
    mqtt.publish(MqttTopics.BUSINESS_INVENTORY, invPayload);

    Map<String, Object> res = new HashMap<>();
    res.put("order", order);
    res.put("consume", cr);
    res.put("wallet", w);
    return res;
  }

  private Map<String, Object> buildPurchaseResult(BizOrder order) {
    ConsumeRecord cr =
        consumeRecordMapper.selectOne(
            Wrappers.<ConsumeRecord>lambdaQuery().eq(ConsumeRecord::getOrderId, order.getId()));
    Wallet w =
        walletMapper.selectOne(
            Wrappers.<Wallet>lambdaQuery().eq(Wallet::getCardNo, order.getCardNo()));
    Map<String, Object> res = new HashMap<>();
    res.put("order", order);
    res.put("consume", cr);
    res.put("wallet", w);
    return res;
  }

  public List<BizOrder> listOrders() {
    return bizOrderMapper.selectList(
        Wrappers.<BizOrder>lambdaQuery().orderByDesc(BizOrder::getCreateTime));
  }

  @Transactional(rollbackFor = Exception.class)
  public void pickup(Long orderId) {
    BizOrder o = bizOrderMapper.selectById(orderId);
    if (o == null) {
      throw new IllegalArgumentException("订单不存在");
    }
    o.setPickupDone(1);
    bizOrderMapper.updateById(o);

    Map<String, Object> payload = new HashMap<>();
    payload.put("event", "pickup");
    payload.put("orderId", orderId);
    payload.put("orderNo", o.getOrderNo());
    payload.put("cardNo", o.getCardNo());
    mqtt.publish(MqttTopics.RFID_PICKUP, payload);
  }
}
