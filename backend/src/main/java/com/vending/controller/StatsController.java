package com.vending.controller;

import com.vending.common.R;
import com.vending.service.StatsService;
import java.util.List;
import java.util.Map;
import lombok.RequiredArgsConstructor;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

@RestController
@RequestMapping("/api/stats")
@RequiredArgsConstructor
public class StatsController {

  private final StatsService statsService;

  @GetMapping("/summary")
  public R<Map<String, Object>> summary() {
    return R.ok(statsService.summary());
  }

  @GetMapping("/by-product")
  public R<List<Map<String, Object>>> byProduct() {
    return R.ok(statsService.byProduct());
  }
}
