# report/ — 期末報告（zh-TW, LaTeX）

以 Markdown 打草稿（`chains/*/README.md`），全部完成後 port 到 `report.tex`
編譯：

```bash
cd report && tectonic report.tex
```

引擎固定 `tectonic`，中文需 `xeCJK` + `Noto Sans CJK TC`（勿改引擎）。

## 報告結構（對應 proposal）

1. **Introduction** — 動機：hypervisor isolation 是雲端/NFV 的安全邊界
2. **Background** — QEMU/KVM 架構、虛擬裝置模擬的攻擊面
3. **Methodology** — 環境（釘版 QEMU、一次性 guest）、重現流程、量測方式
4. **Chain Reproduction**（RQ1）— edu-device / virtio-snd / nvme-dif / VMSCAPE
5. **Defense Matrix**（RQ2）— attack × defense evidence table + 分析
6. **VMSCAPE 機制分析**（RQ3, SOFIA）— 不完整的 branch predictor isolation 模型
7. **Discussion** — 2026 年的 QEMU 標準 hardening 到底擋住哪些攻擊類別
8. **Ethics** — 自有測試環境、公開已修補研究
9. **Conclusion**
