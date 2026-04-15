package com.vending.mqtt;

import com.fasterxml.jackson.databind.ObjectMapper;
import com.vending.config.MqttProperties;
import java.nio.charset.StandardCharsets;
import java.time.Instant;
import java.util.LinkedHashMap;
import java.util.Map;
import javax.annotation.PostConstruct;
import javax.annotation.PreDestroy;
import lombok.extern.slf4j.Slf4j;
import org.eclipse.paho.client.mqttv3.IMqttDeliveryToken;
import org.eclipse.paho.client.mqttv3.MqttCallbackExtended;
import org.eclipse.paho.client.mqttv3.MqttClient;
import org.eclipse.paho.client.mqttv3.MqttConnectOptions;
import org.eclipse.paho.client.mqttv3.MqttMessage;
import org.eclipse.paho.client.mqttv3.persist.MemoryPersistence;
import org.springframework.context.annotation.Lazy;
import org.springframework.stereotype.Component;

/**
 * MQTT：连接 EMQX；服务端发布带 mirror=true；订阅 vending/#。
 */
@Slf4j
@Component
public class MqttPublisher {

  private final MqttProperties props;
  private final MqttInboundService mqttInboundService;
  private final ObjectMapper objectMapper = new ObjectMapper();

  private MqttClient client;

  public MqttPublisher(MqttProperties props, @Lazy MqttInboundService mqttInboundService) {
    this.props = props;
    this.mqttInboundService = mqttInboundService;
  }

  @PostConstruct
  public void init() {
    tryConnect();
  }

  @PreDestroy
  public void destroy() {
    try {
      if (client != null && client.isConnected()) {
        client.disconnect();
      }
    } catch (Exception ignored) {
    }
  }

  private synchronized void tryConnect() {
    try {
      if (client != null && client.isConnected()) {
        return;
      }
      client = new MqttClient(props.getBrokerUrl(), props.getClientId(), new MemoryPersistence());
      MqttConnectOptions opt = new MqttConnectOptions();
      opt.setAutomaticReconnect(true);
      opt.setCleanSession(false);
      if (props.getUsername() != null && !props.getUsername().isEmpty()) {
        opt.setUserName(props.getUsername());
        opt.setPassword(props.getPassword().toCharArray());
      }
      client.setCallback(
          new MqttCallbackExtended() {
            @Override
            public void connectComplete(boolean reconnect, String serverURI) {
              try {
                client.subscribe("vending/#", 0);
                log.info("MQTT 已订阅 vending/#");
              } catch (Exception e) {
                log.warn("MQTT 订阅失败: {}", e.getMessage());
              }
            }

            @Override
            public void connectionLost(Throwable cause) {
              log.warn("MQTT 连接断开");
            }

            @Override
            public void messageArrived(String topic, MqttMessage message) {
              String json = new String(message.getPayload(), java.nio.charset.StandardCharsets.UTF_8);
              mqttInboundService.handle(topic, json);
            }

            @Override
            public void deliveryComplete(IMqttDeliveryToken token) {}
          });
      client.connect(opt);
      log.info("MQTT 已连接 {}", props.getBrokerUrl());
    } catch (Exception e) {
      log.warn("MQTT 连接失败（可启动 EMQX 后重启后端）: {}", e.getMessage());
    }
  }

  public void publish(String topic, Map<String, Object> payload) {
    try {
      tryConnect();
      if (client == null || !client.isConnected()) {
        log.debug("MQTT 未连接，跳过 {}", topic);
        return;
      }
      Map<String, Object> body = new LinkedHashMap<>(payload);
      body.put("mirror", Boolean.TRUE);
      body.putIfAbsent("ts", Instant.now().toString());
      byte[] bytes = objectMapper.writeValueAsString(body).getBytes(StandardCharsets.UTF_8);
      MqttMessage msg = new MqttMessage(bytes);
      msg.setQos(0);
      client.publish(topic, msg);
    } catch (Exception e) {
      log.warn("MQTT 发布失败 {} : {}", topic, e.getMessage());
    }
  }
}
