package com.vending.mqtt;

import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import com.vending.service.OrderService;
import com.vending.service.WalletService;
import java.math.BigDecimal;
import lombok.RequiredArgsConstructor;
import lombok.extern.slf4j.Slf4j;
import org.springframework.stereotype.Service;

/** EMQX 下行：mirror=false 时写入数据库（与 REST 幂等） */
@Slf4j
@Service
@RequiredArgsConstructor
public class MqttInboundService {

  private final ObjectMapper mapper = new ObjectMapper();
  private final WalletService walletService;
  private final OrderService orderService;

  public void handle(String topic, String json) {
    try {
      JsonNode root = mapper.readTree(json);
      if (root.has("mirror") && root.get("mirror").asBoolean()) {
        return;
      }

      if (MqttTopics.RFID_SWIPE.equals(topic)) {
        String card = text(root, "cardNo");
        String uid = text(root, "uidHex");
        if (card != null) {
          walletService.upsertFromMqtt(card, uid);
          log.info("MQTT→DB 刷卡 {}", card);
        }
        return;
      }

      if (MqttTopics.BUSINESS_RECHARGE.equals(topic)) {
        String card = text(root, "cardNo");
        if (card != null && root.has("amount")) {
          JsonNode am = root.get("amount");
          BigDecimal amt =
              am.isNumber()
                  ? BigDecimal.valueOf(am.asDouble())
                  : new BigDecimal(am.asText());
          String reqId = text(root, "requestId");
          walletService.recharge(card, amt, reqId);
          log.info("MQTT→DB 充值 {}", card);
        }
        return;
      }

      if (MqttTopics.CMD_PURCHASE.equals(topic)) {
        String card = text(root, "cardNo");
        Long pid = root.has("productId") ? root.get("productId").asLong() : null;
        int qty = root.has("qty") ? root.get("qty").asInt() : 0;
        String reqId = text(root, "requestId");
        if (card != null && pid != null && qty > 0) {
          orderService.purchase(card, pid, qty, reqId);
          log.info("MQTT→DB 购物 {} {}", card, pid);
        }
      }
    } catch (Exception e) {
      log.warn("MQTT 处理失败 {}: {}", topic, e.getMessage());
    }
  }

  private static String text(JsonNode n, String field) {
    if (n == null || !n.has(field) || n.get(field).isNull()) {
      return null;
    }
    return n.get(field).asText();
  }
}
