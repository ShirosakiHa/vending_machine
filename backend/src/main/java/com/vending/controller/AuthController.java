package com.vending.controller;

import com.vending.common.R;
import java.util.HashMap;
import java.util.Map;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

@RestController
@RequestMapping("/api/auth")
public class AuthController {

  @PostMapping("/login")
  public R<Map<String, String>> login(@RequestBody Map<String, String> body) {
    String u = body.getOrDefault("username", "");
    String p = body.getOrDefault("password", "");
    if ("admin".equals(u) && "123456".equals(p)) {
      Map<String, String> m = new HashMap<>();
      m.put("token", "mock");
      return R.ok(m);
    }
    throw new IllegalArgumentException("账号或密码错误");
  }
}
