package com.vending.common;

import org.springframework.web.bind.annotation.ExceptionHandler;
import org.springframework.web.bind.annotation.RestControllerAdvice;

@RestControllerAdvice
public class GlobalExceptionHandler {

  @ExceptionHandler(IllegalArgumentException.class)
  public R<Void> bad(IllegalArgumentException e) {
    return new R<>(400, e.getMessage(), null);
  }

  @ExceptionHandler(Exception.class)
  public R<Void> handle(Exception e) {
    return R.fail(e.getMessage() == null ? "服务器错误" : e.getMessage());
  }
}
