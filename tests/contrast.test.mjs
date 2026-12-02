import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { stripTypeScriptTypes } from 'node:module';
import { test } from 'node:test';

const source = readFileSync(new URL('../entry/src/main/ets/components/AccessibleColors.ets', import.meta.url), 'utf8');
const values = await import('data:text/javascript;base64,' + Buffer.from(stripTypeScriptTypes(source)).toString('base64'));

function luminance(hex) {
  const rgb = hex.slice(1).match(/../g).map(channel => parseInt(channel, 16) / 255)
    .map(channel => channel <= 0.04045 ? channel / 12.92 : ((channel + 0.055) / 1.055) ** 2.4);
  return 0.2126 * rgb[0] + 0.7152 * rgb[1] + 0.0722 * rgb[2];
}

function contrast(a, b) {
  const light = Math.max(luminance(a), luminance(b));
  const dark = Math.min(luminance(a), luminance(b));
  return (light + 0.05) / (dark + 0.05);
}

function verify(label, foreground, background, threshold) {
  const ratio = contrast(foreground, background);
  assert.ok(ratio > threshold, `${label} ${foreground} over ${background}: ${ratio.toFixed(2)}:1`);
  return ratio;
}

test('正文、操作及房间标签达到 4.5:1', () => {
  const c = values;
  for (const ink of [c.SUMMARY_COPY, c.SUMMARY_AMOUNT]) {
    for (const gradientStop of [c.SUMMARY_DARK, c.SUMMARY_MID, c.SUMMARY_LIGHT]) {
      verify('首页渐变文字', ink, gradientStop, 4.5);
    }
  }
  for (const bg of [c.CLAY_ACTION, c.GREEN_ACTION]) verify('实色按钮', c.ON_ACTION, bg, 4.5);
  for (const bg of ['#F3E6D3', '#F4E6D1', '#F6EDDF', '#FFFCF6']) verify('输入提示', c.FIELD_HINT, bg, 4.5);
  for (const bg of [c.ROOM_LABEL, c.ROOM_LABEL_ACTIVE, c.ROOM_LABEL_QUIET]) {
    verify('房间标签', c.ROOM_LABEL_INK, bg, 4.5);
    verify('房间标签边界', c.ROOM_LABEL_EDGE, bg, 3);
  }
});

test('导航图标、图表、进度和滑杆对比度高于 3:1', () => {
  const c = values;
  const base = '../entry/src/main/resources/base/media/';
  for (const file of ['nav_home', 'nav_bills', 'nav_stats', 'nav_profile', 'nav_add']) {
    const stroke = readFileSync(new URL(base + file + '.svg', import.meta.url), 'utf8')
      .match(/stroke="(#[0-9A-Fa-f]{6})"/)[1];
    for (const bg of (file === 'nav_add' ? [c.CLAY_ACTION] : ['#FFFAEE', '#F2DABC'])) verify(file, stroke, bg, 3);
  }
  for (const id of ['food', 'drink', 'study', 'digital', 'clothing', 'daily', 'transport', 'entertainment', 'sports', 'other']) {
    for (const bg of [c.CHART_SURFACE, c.FLOW_SURFACE]) verify(id, c.chartCategoryColor(id), bg, 3);
  }
  for (const ink of [c.FLOW_INCOME, c.FLOW_GAP, c.FLOW_QUIET]) verify('流向', ink, c.FLOW_SURFACE, 3);
  for (const ink of [c.REPLAY_BAR, c.REPLAY_UPCOMING, c.CLAY_ACTION]) verify('回放柱', ink, '#FFFAF2', 3);
  for (const bg of ['#FFF5E6', '#FFFDF8']) verify('滑杆轨道', c.SLIDER_TRACK, bg, 3);
  for (const ink of [c.GREEN_ACTION, c.CLAY_ACTION]) verify('余额对比图', ink, c.FORECAST_TRACK, 3);
  for (const ink of [c.JAR_USED, c.JAR_OVER]) verify('预算水位', ink, c.JAR_EMPTY, 3);
});
