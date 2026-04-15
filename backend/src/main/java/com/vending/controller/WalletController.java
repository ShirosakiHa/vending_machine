package com.vending.controller;

import com.vending.common.R;
import com.vending.dto.RechargeReq;
import com.vending.dto.WalletVerifyReq;
import com.vending.entity.RechargeRecord;
import com.vending.entity.Wallet;
import com.vending.service.WalletService;
import java.util.List;
import lombok.RequiredArgsConstructor;
import org.springframework.web.bind.annotation.*;

@RestController
@RequestMapping("/api/wallet")
@RequiredArgsConstructor
public class WalletController {

  private final WalletService walletService;

  /** 模拟 13.56M 刷卡：建档 / 更新 UID */
  @PostMapping("/verify")
  public R<Wallet> verify(@RequestBody WalletVerifyReq req) {
    return R.ok(walletService.verifyOrCreate(req.getCardNo(), req.getUidHex()));
  }

  @GetMapping("/{cardNo}")
  public R<Wallet> get(@PathVariable String cardNo) {
    Wallet w = walletService.getByCardNo(cardNo);
    if (w == null) {
      throw new IllegalArgumentException("卡不存在");
    }
    return R.ok(w);
  }

  @PostMapping("/recharge")
  public R<RechargeRecord> recharge(@RequestBody RechargeReq req) {
    return R.ok(
        walletService.recharge(req.getCardNo(), req.getAmount(), req.getRequestId()));
  }

  @GetMapping("/recharge/list")
  public R<List<RechargeRecord>> rechargeList(@RequestParam String cardNo) {
    return R.ok(walletService.listRecharge(cardNo));
  }
}
