package com.vending.service;

import com.baomidou.mybatisplus.core.toolkit.Wrappers;
import com.vending.entity.Inventory;
import com.vending.entity.Product;
import com.vending.mapper.InventoryMapper;
import com.vending.mapper.ProductMapper;
import com.vending.mqtt.MqttPublisher;
import com.vending.mqtt.MqttTopics;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import org.springframework.context.annotation.Lazy;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

/** 库存：查看 / 修改 + 预警字段 lowStock（阈值 10） */
@Service
public class InventoryService {

  public static final int WARN_THRESHOLD = 10;

  private final ProductMapper productMapper;
  private final InventoryMapper inventoryMapper;
  private final MqttPublisher mqtt;

  public InventoryService(
      ProductMapper productMapper,
      InventoryMapper inventoryMapper,
      @Lazy MqttPublisher mqtt) {
    this.productMapper = productMapper;
    this.inventoryMapper = inventoryMapper;
    this.mqtt = mqtt;
  }

  public List<Map<String, Object>> listRows() {
    List<Product> products = productMapper.selectList(Wrappers.<Product>lambdaQuery().orderByAsc(Product::getId));
    List<Map<String, Object>> rows = new ArrayList<>();
    for (Product p : products) {
      Inventory inv =
          inventoryMapper.selectOne(
              Wrappers.<Inventory>lambdaQuery().eq(Inventory::getProductId, p.getId()));
      int stock = inv == null ? 0 : inv.getStock();
      Map<String, Object> m = new HashMap<>();
      m.put("productId", p.getId());
      m.put("name", p.getName());
      m.put("price", p.getPrice());
      m.put("stock", stock);
      m.put("lowStock", stock < WARN_THRESHOLD);
      rows.add(m);
    }
    return rows;
  }

  @Transactional(rollbackFor = Exception.class)
  public void setStock(Long productId, int stock, String reason) {
    if (stock < 0) {
      throw new IllegalArgumentException("库存不能为负");
    }
    Product p = productMapper.selectById(productId);
    if (p == null) {
      throw new IllegalArgumentException("商品不存在");
    }
    Inventory inv =
        inventoryMapper.selectOne(
            Wrappers.<Inventory>lambdaQuery().eq(Inventory::getProductId, productId));
    if (inv == null) {
      inv = new Inventory();
      inv.setProductId(productId);
      inv.setStock(stock);
      inventoryMapper.insert(inv);
    } else {
      inv.setStock(stock);
      inventoryMapper.updateById(inv);
    }

    Map<String, Object> payload = new HashMap<>();
    payload.put("type", "inventory");
    payload.put("productId", productId);
    payload.put("productName", p.getName());
    payload.put("stock", stock);
    payload.put("reason", reason == null ? "adjust" : reason);
    mqtt.publish(MqttTopics.BUSINESS_INVENTORY, payload);
  }
}
