package com.vending.config;

import lombok.Data;
import org.springframework.boot.context.properties.ConfigurationProperties;
import org.springframework.stereotype.Component;

@Data
@Component
@ConfigurationProperties(prefix = "mqtt")
public class MqttProperties {

  /** Broker 地址，如 tcp://127.0.0.1:1883 */
  private String brokerUrl = "tcp://127.0.0.1:1883";
  private String clientId = "vending-java-server";
  private String username = "";
  private String password = "";
}
