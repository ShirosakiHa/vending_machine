package com.vending.service;

import com.baomidou.mybatisplus.core.toolkit.Wrappers;
import com.vending.entity.ConsumeRecord;
import com.vending.mapper.ConsumeRecordMapper;
import java.util.List;
import lombok.RequiredArgsConstructor;
import org.springframework.stereotype.Service;

@Service
@RequiredArgsConstructor
public class ConsumeQueryService {

  private final ConsumeRecordMapper consumeRecordMapper;

  public List<ConsumeRecord> listByCard(String cardNo) {
    return consumeRecordMapper.selectList(
        Wrappers.<ConsumeRecord>lambdaQuery()
            .eq(ConsumeRecord::getCardNo, cardNo.trim())
            .orderByDesc(ConsumeRecord::getCreateTime));
  }

  public List<ConsumeRecord> listAll() {
    return consumeRecordMapper.selectList(
        Wrappers.<ConsumeRecord>lambdaQuery().orderByDesc(ConsumeRecord::getCreateTime));
  }
}
