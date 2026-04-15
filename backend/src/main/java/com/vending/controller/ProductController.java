package com.vending.controller;

import com.vending.common.R;
import com.vending.dto.PriceUpdateReq;
import com.vending.dto.ProductCreateReq;
import com.vending.entity.Product;
import com.vending.service.ProductService;
import java.util.List;
import lombok.RequiredArgsConstructor;
import org.springframework.web.bind.annotation.*;

@RestController
@RequestMapping("/api/product")
@RequiredArgsConstructor
public class ProductController {

  private final ProductService productService;

  @GetMapping("/list")
  public R<List<Product>> list() {
    return R.ok(productService.list());
  }

  @GetMapping("/{id}")
  public R<Product> get(@PathVariable Long id) {
    Product p = productService.get(id);
    if (p == null) {
      throw new IllegalArgumentException("商品不存在");
    }
    return R.ok(p);
  }

  @PostMapping
  public R<Product> create(@RequestBody ProductCreateReq req) {
    int stock = req.getStock() == null ? 0 : req.getStock();
    return R.ok(
        productService.create(req.getName(), req.getPrice(), req.getRemark(), stock));
  }

  @PutMapping
  public R<Void> update(@RequestBody Product p) {
    productService.update(p);
    return R.ok();
  }

  @PutMapping("/{id}/price")
  public R<Void> price(@PathVariable Long id, @RequestBody PriceUpdateReq req) {
    productService.updatePrice(id, req.getPrice());
    return R.ok();
  }

  @DeleteMapping("/{id}")
  public R<Void> delete(@PathVariable Long id) {
    productService.delete(id);
    return R.ok();
  }
}
