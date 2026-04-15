package com.vending.common;

import lombok.AllArgsConstructor;
import lombok.Data;
import lombok.NoArgsConstructor;

/**
 * 统一返回结果（REST）
 */
@Data
@NoArgsConstructor
@AllArgsConstructor
public class R<T> {

  private int code;
  private String msg;
  private T data;

  public static <T> R<T> ok(T data) {
    return new R<>(200, "ok", data);
  }

  public static R<Void> ok() {
    return new R<>(200, "ok", null);
  }

  public static <T> R<T> fail(String msg) {
    return new R<>(500, msg, null);
  }
}
