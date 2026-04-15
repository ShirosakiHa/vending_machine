package com.vending.service;

import com.baomidou.mybatisplus.core.toolkit.Wrappers;
import com.vending.entity.RechargeRecord;
import com.vending.entity.Wallet;
import com.vending.mapper.RechargeRecordMapper;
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

/** 校园卡：刷卡建档、充值；MQTT 由服务端发布带 mirror=true */
@Service
public class WalletService {

  private final WalletMapper walletMapper;
  private final RechargeRecordMapper rechargeRecordMapper;
  private final MqttPublisher mqtt;

  public WalletService(
      WalletMapper walletMapper,
      RechargeRecordMapper rechargeRecordMapper,
      @Lazy MqttPublisher mqtt) {
    this.walletMapper = walletMapper;
    this.rechargeRecordMapper = rechargeRecordMapper;
    this.mqtt = mqtt;
  }

  /** 仅数据库：供 MQTT 订阅（mirror=false）或内部复用 */
  @Transactional(rollbackFor = Exception.class)
  public void upsertFromMqtt(String cardNo, String uidHex) {
    doUpsertWallet(cardNo, uidHex);
  }

  private Wallet doUpsertWallet(String cardNo, String uidHex) {
    if (cardNo == null || cardNo.trim().isEmpty()) {
      throw new IllegalArgumentException("卡号不能为空");
    }
    cardNo = cardNo.trim();
    Wallet w =
        walletMapper.selectOne(Wrappers.<Wallet>lambdaQuery().eq(Wallet::getCardNo, cardNo));
    if (w == null) {
      w = new Wallet();
      w.setCardNo(cardNo);
      w.setUidHex(uidHex);
      w.setBalance(BigDecimal.ZERO);
      w.setLabel("校园卡");
      walletMapper.insert(w);
    } else {
      if (uidHex != null && !uidHex.isEmpty()) {
        w.setUidHex(uidHex);
        walletMapper.updateById(w);
      }
    }
    return w;
  }

  /** REST 刷卡：入库 + 服务端 MQTT（mirror=true，订阅端忽略） */
  @Transactional(rollbackFor = Exception.class)
  public Wallet verifyOrCreate(String cardNo, String uidHex) {
    Wallet w = doUpsertWallet(cardNo, uidHex);
    Map<String, Object> swipe = new HashMap<>();
    swipe.put("event", "swipe");
    swipe.put("cardNo", w.getCardNo());
    swipe.put("uidHex", w.getUidHex());
    swipe.put("balance", w.getBalance());
    mqtt.publish(MqttTopics.RFID_SWIPE, swipe);
    return w;
  }

  public Wallet getByCardNo(String cardNo) {
    return walletMapper.selectOne(
        Wrappers.<Wallet>lambdaQuery().eq(Wallet::getCardNo, cardNo.trim()));
  }

  @Transactional(rollbackFor = Exception.class)
  public RechargeRecord recharge(String cardNo, BigDecimal amount, String requestId) {
    if (amount == null || amount.compareTo(new BigDecimal("0.01")) < 0) {
      throw new IllegalArgumentException("充值金额至少 0.01");
    }
    if (requestId != null && !requestId.isBlank()) {
      RechargeRecord exist =
          rechargeRecordMapper.selectOne(
              Wrappers.<RechargeRecord>lambdaQuery()
                  .eq(RechargeRecord::getRequestId, requestId));
      if (exist != null) {
        return exist;
      }
    }

    Wallet w = getByCardNo(cardNo);
    if (w == null) {
      w = doUpsertWallet(cardNo, null);
    }
    amount = amount.setScale(2, RoundingMode.HALF_UP);
    w.setBalance(w.getBalance().add(amount));
    walletMapper.updateById(w);

    RechargeRecord r = new RechargeRecord();
    r.setRequestId(requestId == null || requestId.isBlank() ? null : requestId);
    r.setCardNo(w.getCardNo());
    r.setAmount(amount);
    r.setBalanceAfter(w.getBalance());
    rechargeRecordMapper.insert(r);

    Map<String, Object> payload = new HashMap<>();
    payload.put("type", "recharge");
    payload.put("cardNo", w.getCardNo());
    payload.put("amount", amount);
    payload.put("balanceAfter", w.getBalance());
    if (requestId != null) {
      payload.put("requestId", requestId);
    }
    mqtt.publish(MqttTopics.BUSINESS_RECHARGE, payload);

    return r;
  }

  public List<RechargeRecord> listRecharge(String cardNo) {
    return rechargeRecordMapper.selectList(
        Wrappers.<RechargeRecord>lambdaQuery()
            .eq(RechargeRecord::getCardNo, cardNo.trim())
            .orderByDesc(RechargeRecord::getCreateTime));
  }
}
