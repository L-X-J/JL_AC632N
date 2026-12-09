# Rider CoreTemp v0.0.2 国产贴片物料选型

按一块板的 21 个实装位号选型。原工程的 17 个型号在国产方案中对应 18 个型号，D4 和 D5 各用一款保护器件。国产按中国大陆品牌统计，单批次原产地以供应商交付信息为准。电池、线束和 GT-M601 柔性探头另购。

[嘉立创 FA 询价表](Rider-FA-BOM.xlsx)按用户提供的匹配模板整理。16 款已核对立创 C 料号。C6 和 J1 按原厂型号询价，若 FA 未匹配到可向厂家询样。FA 型号栏留给平台返回的编号。

## 单板用量与价格

2026-11-25 查询。表中两列价格均为立创商城中国站公开商品页的人民币参考单价。商城页面展示价随批量、库存和日期变化，部分原件已无现货。点击料号可核对。U1 沿用工程料号，单价待询。

| 位号 | 数量 | 原料号 | 国产品牌及厂家型号 | 立创料号或原厂 | 原参考价（元/件） | 国产参考价（元/件） |
|---|---:|---|---|---|---:|---:|
| ANT1 | 1 | [C17430588](https://item.szlcsc.com/18559778.html) | Sunlord(顺络) · SLDA31-2R450G-S2TF | [C6807751](https://item.szlcsc.com/7769217.html) | 3.24 | 0.2984 |
| C1、C2、C3 | 3 | [C5673](https://item.szlcsc.com/6132.html) | FH(风华) · 0603X105K250NT | [C89376](https://item.szlcsc.com/90556.html) | 0.0987 | 0.052 |
| C4 | 1 | [C15850](https://item.szlcsc.com/16532.html) | FH(风华) · 0805X106K250NT | [C40894](https://item.szlcsc.com/41878.html) | 0.095 | 0.18 |
| C5、C9 | 2 | [C14663](https://item.szlcsc.com/15331.html) | FH(风华) · 0603B104K500NT | [C30926](https://item.szlcsc.com/31683.html) | 0.0146 | 0.0125 |
| C6 | 1 | [C88922](https://item.szlcsc.com/90102.html) | FH(风华) · 0402HQ1R5A500NT | [原厂询价](https://www.fhcomp.com/en/product_page/?code=010100&page=14) | 0.139 | 待询 |
| D1 | 1 | [C142276](https://item.szlcsc.com/153607.html) | KENTO · KT-0603R | [C2286](https://item.szlcsc.com/2659.html) | 0.1078 | 0.0216 |
| D2 | 1 | [C72041](https://item.szlcsc.com/73150.html) | KENTO · KT-0603B | [C2288](https://item.szlcsc.com/2661.html) | 0.0651 | 0.0308 |
| D3 | 1 | [C85402](https://item.szlcsc.com/86575.html) | ElecSuper(静芯) · PESD5V0S1UL,315-ES | [C22464596](https://item.szlcsc.com/24157140.html) | 0.0594 | 0.0444 |
| D4 | 1 | [C85401](https://item.szlcsc.com/86574.html) | Wayon(上海维安) · WE05DRF-B | [C3039410](https://item.szlcsc.com/3593140.html) | 0.172 | 0.0833 |
| D5 | 1 | [C85401](https://item.szlcsc.com/86574.html) | ElecSuper(静芯) · ESD5341N-ES | [C5199191](https://item.szlcsc.com/5883991.html) | 0.172 | 0.0455 |
| J1 | 1 | [C20088622](https://item.szlcsc.com/21417396.html) | SCONDAR · SCT1200WRS-02E1BE107 | [原厂询价](https://www.scondar.com/ach-1-2mm-pitch-connectors/bmxxb-achss-a-gan-etf/) | 0.757 | 待询 |
| Q1 | 1 | [C15127](https://item.szlcsc.com/15801.html) | UMW(友台半导体) · AO3401A | [C347476](https://item.szlcsc.com/324136.html) | 0.2698 | 0.093 |
| R1 | 1 | [C23195](https://item.szlcsc.com/23922.html) | FOJAN(富捷) · FRC0603F5110TS | [C55020382](https://item.szlcsc.com/58613962.html) | 0.0058 | 0.0044 |
| R2 | 1 | [C21190](https://item.szlcsc.com/21904.html) | FOJAN(富捷) · FRC0603F1001TS | [C2907002](https://item.szlcsc.com/3180515.html) | 0.0044 | 0.0041 |
| R3 | 1 | [C23162](https://item.szlcsc.com/23889.html) | FOJAN(富捷) · FRC0603F4701TS | [C2907034](https://item.szlcsc.com/3180547.html) | 0.0059 | 0.004 |
| SW1 | 1 | [C720477](https://item.szlcsc.com/763484.html) | XUNPU(讯普) · TS-1088-AR02016 | [C720477](https://item.szlcsc.com/763484.html) | 0.1677 | 0.1677 |
| U1 | 1 | C5440137 | JL(杰理) · AC6321A4 | [C5440137](https://jlcpcb.com/partdetail/JieLiTech-AC6321A4/C5440137) | 待询 | 待询 |
| Y1 | 1 | [C70590](https://item.szlcsc.com/71688.html) | YXC(扬兴晶振) · X322524MOB4SI | [C70590](https://item.szlcsc.com/71688.html) | 0.2619 | 0.2619 |

**可比的 18 个位号**（扣除 C6、J1、U1）按每板用量乘以上述参考单价，原方案约 ¥4.95，国产方案约 ¥1.42，差额约 ¥3.53/板。最大差额来自 ANT1。C4 的国产件每板贵 ¥0.085，保留了原设计的 0805、25 V、X5R 和 ±10% 容差。

另按 **100 块板**的实际用量，比对有公开数量阶梯的 LCSC 国际站料号。再排除 ANT1，剩余 17 个位号小计从 US$47.57 降至 US$40.74，同一料号合并计量（原 D4/D5 共 200 只）。两组对比各自采用同一渠道；小计仅计器件，贴片扩展库上料费、损耗、运费和税费以嘉立创工单为准。[原 D4/D5 阶梯价](https://www.lcsc.com/product-detail/C85401.html) · [国产 D4 阶梯价](https://www.lcsc.com/product-detail/C3039410.html) · [国产 D5 阶梯价](https://www.lcsc.com/product-detail/C5199191.html)

## 与现板的适配

- **陶瓷天线与匹配。** 顺络 ANT1 为 3.2 × 1.6 mm，1 脚馈电，2 脚仅焊接固定，与现板网络一致。原厂在 90 × 40 mm 评估板上给出的射频性能不能直接沿用到 27 × 18.5 mm 的穿戴板。首件按 S2TF 图核对端头、焊盘与板角净空；C6 以风华 1.5 pF、±0.05 pF 起调，C7/C8 留空。装入电池、外壳并佩戴后复测 2.402–2.480 GHz 匹配和收发，再定匹配值。[顺络该型号规格书，第 3–4 页](https://fcc.report/FCC-ID/2AWWH-CINSCAVV/7842149.pdf) · [风华高 Q 电容](https://www.fhcomp.com/en/product_page/?code=010100&page=14)
- **三处静电保护。** D3 的 1 脚接 VBAT、2 脚接地，选单向 5 V、15 A（8/20 µs）的静芯料。规格书给出的 5 V 漏电上限为 1 µA，首件量休眠电流。D4 位于天线馈线，选上海维安的双向、典型 0.3 pF 器件。D5 用静芯单向、典型 0.5 pF 器件，1 脚接 M601_DQ，2 脚接地。三者均为 DFN1006 类封装，投贴前按各自推荐焊盘复核钢网及方向。R3 继续实装 4.7 kΩ、±1%，上拉到 VDDIO。[D3 规格](https://atta.szlcsc.com/upload/public/pdf/source/20260127/1CA1627F0846EAD565045BA4E7B9DF1E.pdf) · [D4 规格](https://atta.szlcsc.com/upload/public/pdf/source/20221110/C9AB51E7C72F78DCFED0BF81DEA0C698.pdf) · [D5 规格](https://atta.szlcsc.com/upload/public/pdf/source/20250407/9527E74FC499D391C16A849021B6A7B0.pdf)
- **电池座与线束。** SCONDAR 将所选两位板座直接对应到原 JST BM02B-ACHSS-GAN-ETF。配同厂两位线壳 SCT1200H-02BWT107 一只及与线规、镀层相配的 SCT1200T 端子两只，每台一套，在电池线束工单采购。间距 1.2 mm、对插高度 1.4 mm。样件核对两个固定脚、1 脚电池正极、2 脚负极、插拔和出线空间，再确认现有上盖。[板座对应关系](https://www.scondar.com/ach-1-2mm-pitch-connectors/bmxxb-achss-a-gan-etf/) · [线壳采购型号](https://www.scondar.com/ach-1-2mm-pitch-connectors/achr-xxv-a-s/)
- **供电、指示与按键。** Q1 的友台 AO3401A 为 −30 V P 沟道 SOT-23，G/S/D 依次对应焊盘 1/2/3。D1、D2 使用匡通顶发光 0603，贴片方向按阴极对 GND 核对，开盖时在低电量下复核蓝灯亮度。SW1 保留讯普原型号与单键位置；杰理 U1 和扬兴 Y1 也沿用原型号。[友台规格书](https://datasheet.lcsc.com/lcsc/2411121106_UMW-Youtai-Semiconductor-Co---Ltd--AO3401A_C347476.pdf)
