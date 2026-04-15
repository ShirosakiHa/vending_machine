package com.vending.dto;

import lombok.Data;

@Data
public class WalletVerifyReq {
  private String cardNo;
  private String uidHex;
}
