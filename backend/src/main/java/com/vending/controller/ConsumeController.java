package com.vending.controller;

import com.vending.common.R;
import com.vending.entity.ConsumeRecord;
import com.vending.service.ConsumeQueryService;
import java.util.List;
import lombok.RequiredArgsConstructor;
import org.springframework.web.bind.annotation.*;

@RestController
@RequestMapping("/api/consume")
@RequiredArgsConstructor
public class ConsumeController {

  private final ConsumeQueryService consumeQueryService;

  @GetMapping("/list")
  public R<List<ConsumeRecord>> list(
      @RequestParam(required = false) String cardNo) {
    if (cardNo == null || cardNo.isEmpty()) {
      return R.ok(consumeQueryService.listAll());
    }
    return R.ok(consumeQueryService.listByCard(cardNo));
  }
}
