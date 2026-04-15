package com.vending.mqtt;

/** 与前端 / EMQX 约定主题 */
public final class MqttTopics {

  public static final String RFID_SWIPE = "vending/rfid/swipe";
  public static final String RFID_PICKUP = "vending/rfid/pickup";
  public static final String BUSINESS_CONSUME = "vending/business/consume";
  public static final String BUSINESS_RECHARGE = "vending/business/recharge";
  public static final String BUSINESS_INVENTORY = "vending/business/inventory";
  public static final String BUSINESS_PRODUCT = "vending/business/product";
  public static final String MACHINE_CONSUME = "vending/machine/consume";
  /** 纯 MQTT 下单（与 REST 共用 requestId 幂等） */
  public static final String CMD_PURCHASE = "vending/cmd/purchase";

  private MqttTopics() {}
}
