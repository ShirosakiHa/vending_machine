package com.vending.service;

import com.vending.entity.ConsumeRecord;
import com.vending.mapper.BizOrderMapper;
import com.vending.mapper.ConsumeRecordMapper;
import java.math.BigDecimal;
import java.math.RoundingMode;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import java.util.stream.Collectors;
import lombok.RequiredArgsConstructor;
import org.springframework.stereotype.Service;

/** 销售统计 */
@Service
@RequiredArgsConstructor
public class StatsService {

  private final BizOrderMapper bizOrderMapper;
  private final ConsumeRecordMapper consumeRecordMapper;

  public Map<String, Object> summary() {
    long orderCount = bizOrderMapper.selectCount(null);
    List<ConsumeRecord> list = consumeRecordMapper.selectList(null);
    BigDecimal totalAmount = BigDecimal.ZERO;
    int totalQty = 0;
    for (ConsumeRecord c : list) {
      if (c.getTotal() != null) {
        totalAmount = totalAmount.add(c.getTotal());
      }
      if (c.getQty() != null) {
        totalQty += c.getQty();
      }
    }
    Map<String, Object> m = new HashMap<>();
    m.put("orderCount", orderCount);
    m.put("consumeCount", list.size());
    m.put("totalAmount", totalAmount.setScale(2, RoundingMode.HALF_UP));
    m.put("totalQty", totalQty);
    return m;
  }

  /** 按商品汇总销量 / 销售额 */
  public List<Map<String, Object>> byProduct() {
    List<ConsumeRecord> list = consumeRecordMapper.selectList(null);
    Map<String, List<ConsumeRecord>> g =
        list.stream().collect(Collectors.groupingBy(ConsumeRecord::getProductName));
    return g.entrySet().stream()
        .map(
            e -> {
              String name = e.getKey() == null ? "未知" : e.getKey();
              int qty =
                  e.getValue().stream()
                      .mapToInt(c -> c.getQty() == null ? 0 : c.getQty())
                      .sum();
              BigDecimal amt = BigDecimal.ZERO;
              for (ConsumeRecord c : e.getValue()) {
                if (c.getTotal() != null) {
                  amt = amt.add(c.getTotal());
                }
              }
              Map<String, Object> row = new HashMap<>();
              row.put("productName", name);
              row.put("qty", qty);
              row.put("amount", amt.setScale(2, RoundingMode.HALF_UP));
              return row;
            })
        .collect(Collectors.toList());
  }
}
