package com.vending.controller;

import com.vending.common.R;
import com.vending.dto.InventoryUpdateReq;
import com.vending.service.InventoryService;
import java.util.List;
import java.util.Map;
import lombok.RequiredArgsConstructor;
import org.springframework.web.bind.annotation.*;

@RestController
@RequestMapping("/api/inventory")
@RequiredArgsConstructor
public class InventoryController {

  private final InventoryService inventoryService;

  @GetMapping("/list")
  public R<List<Map<String, Object>>> list() {
    return R.ok(inventoryService.listRows());
  }

  @PutMapping("/{productId}")
  public R<Void> update(
      @PathVariable Long productId, @RequestBody InventoryUpdateReq req) {
    if (req.getStock() == null) {
      throw new IllegalArgumentException("stock 必填");
    }
    inventoryService.setStock(productId, req.getStock(), req.getReason());
    return R.ok();
  }
}
