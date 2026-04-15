package com.vending.service;

import com.baomidou.mybatisplus.core.toolkit.Wrappers;
import com.vending.entity.Inventory;
import com.vending.entity.Product;
import com.vending.mapper.InventoryMapper;
import com.vending.mapper.ProductMapper;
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
public class ProductService {

  private final ProductMapper productMapper;
  private final InventoryMapper inventoryMapper;
  private final MqttPublisher mqtt;

  public ProductService(
      ProductMapper productMapper,
      InventoryMapper inventoryMapper,
      @Lazy MqttPublisher mqtt) {
    this.productMapper = productMapper;
    this.inventoryMapper = inventoryMapper;
    this.mqtt = mqtt;
  }

  public List<Product> list() {
    return productMapper.selectList(Wrappers.<Product>lambdaQuery().orderByDesc(Product::getId));
  }

  public Product get(Long id) {
    return productMapper.selectById(id);
  }

  @Transactional(rollbackFor = Exception.class)
  public Product create(String name, BigDecimal price, String remark, int initialStock) {
    if (name == null || name.isEmpty()) {
      throw new IllegalArgumentException("商品名称不能为空");
    }
    Product p = new Product();
    p.setName(name.trim());
    p.setPrice(price == null ? BigDecimal.ZERO : price.setScale(2, RoundingMode.HALF_UP));
    p.setRemark(remark);
    productMapper.insert(p);

    Inventory inv = new Inventory();
    inv.setProductId(p.getId());
    inv.setStock(Math.max(initialStock, 0));
    inventoryMapper.insert(inv);

    Map<String, Object> payload = new HashMap<>();
    payload.put("type", "product_create");
    payload.put("productId", p.getId());
    payload.put("name", p.getName());
    payload.put("price", p.getPrice());
    payload.put("stock", inv.getStock());
    mqtt.publish(MqttTopics.BUSINESS_PRODUCT, payload);

    return p;
  }

  @Transactional(rollbackFor = Exception.class)
  public void update(Product p) {
    if (p.getId() == null) {
      throw new IllegalArgumentException("id 不能为空");
    }
    if (p.getPrice() != null) {
      p.setPrice(p.getPrice().setScale(2, RoundingMode.HALF_UP));
    }
    productMapper.updateById(p);

    Map<String, Object> payload = new HashMap<>();
    payload.put("type", "product_update");
    payload.put("product", p);
    mqtt.publish(MqttTopics.BUSINESS_PRODUCT, payload);
  }

  @Transactional(rollbackFor = Exception.class)
  public void updatePrice(Long id, BigDecimal price) {
    Product p = productMapper.selectById(id);
    if (p == null) {
      throw new IllegalArgumentException("商品不存在");
    }
    p.setPrice(price.setScale(2, RoundingMode.HALF_UP));
    productMapper.updateById(p);

    Map<String, Object> payload = new HashMap<>();
    payload.put("type", "price_update");
    payload.put("productId", id);
    payload.put("price", p.getPrice());
    mqtt.publish(MqttTopics.BUSINESS_PRODUCT, payload);
  }

  @Transactional(rollbackFor = Exception.class)
  public void delete(Long id) {
    productMapper.deleteById(id);

    Map<String, Object> payload = new HashMap<>();
    payload.put("type", "product_delete");
    payload.put("productId", id);
    mqtt.publish(MqttTopics.BUSINESS_PRODUCT, payload);
  }
}
