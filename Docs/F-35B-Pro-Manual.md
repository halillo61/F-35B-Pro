# F-35B Lightning II Pro (JSBSim) — Pilot Kılavuzu

## Kısayollar

Tuşların kaynağı `F-35B-Pro-set.xml` dosyasıdır. Harflerde büyük/küçük ayrımı vardır (`Shift` ile gösterilir).

### Güç ve motor
| Tuş | İşlev |
|---|---|
| `}` | Batarya ve elektrik barasını aç (IPP/APU) |
| `s` | F135-PW-600 motorunu ateşle ve çalıştır |
| `{` | Cold & Dark Shutdown (havada veya 30 kt üzerinde 3 sn içinde ikinci kez basılmalı) |
| `Ctrl+F` | Fuel Dump Aç / Kapa |

### STOVL ve uçuş
| Tuş | İşlev |
|---|---|
| `f` | STOVL Modu (CTOL ↔ STOVL, <250 kt) |
| `d` | Auto-Hover Aç / Kapa |
| `Shift+D` | Otomatik Dikey İniş (Auto-VL): PCD VL menüsü; aktif inişi iptal eder |
| `Ctrl+B` | Hava freni Aç / Kapa |
| `k` / `j` | Hava frenini kademeli aç / kapat |
| `Delete` | FBW Override Aç / Kapa |
| `c` | Kanopi Aç / Kapa |

### Ekranlar
| Tuş | İşlev |
|---|---|
| `h` | HMDS / HUD Aç / Kapa |
| `Shift+H` | HUD Gündüz (siyah) / Gece (yeşil) |
| `Shift+C` | Kanopi modu: Gold ITO / Gece Görüşü / Tam Şeffaf |
| `Ctrl+Y` | PCD 2D penceresi Aç / Kapa |

### Radar ve silah
| Tuş | İşlev |
|---|---|
| `r` | APG-81 radar modunu değiştir |
| `<` / `>` | TSD harita / radar menzilini azalt / artır (5–160 NM) |
| `m` | Master Arm (SAFE / ARMED) |
| `q` | Silah seç |
| `e` | Seçili silahı ateşle (Master Arm gerekir) |
| `Ctrl+O` | İç silah yuvası kapakları Aç / Kapa |

### Test
| Tuş | İşlev |
|---|---|
| `Shift+T` | QA Flight Test Bench Aç / Kapa |

## Çalıştırma ve Kapatma
1. `}` ile elektriği aç, BIT testinin bitmesini bekle.
2. `s` ile motoru çalıştır.
3. Kapatmak için `{` kullan. Yerde ve 30 kt altında hemen kapanır; diğer durumlarda onay için 3 sn içinde tekrar basılır. Aynı koruma PCD `START` tuşu ve menüdeki Shutdown için de geçerlidir.

## STOVL Dikey İniş / Kalkış Prosedürü
1. Hızı **180 kt** altına düşür (`f` 250 kt altında kabul edilir, ancak 180 kt üzerinde sistem otomatik olarak CTOL'a döner).
2. `f` ile **STOVL** modunu aç; nozul 90° döner, LiftFan devreye girer.
3. Dikey itki 40.500 lb: hover için toplam ağırlık **39.500 lb** altında olmalı (tam yakıtla hover olmaz, `HOVER WEIGHT` uyarısı çıkar). `Ctrl+F` ile yakıt at (1500 lb rezervde otomatik durur).
4. `d` ile **Auto-Hover** aç. %50 gaz irtifayı korur; altı alçalma, üstü tırmanmadır.
5. Otomatik iniş için `Shift+D` ile VL menüsünü aç ve iniş noktasını seç.
6. Normal uçuşa dönmek için `d` (Auto-Hover açıksa) veya `f` ile **CTOL** moduna geç.

## PCD Ekranı
- Sol yarı: TSD (topografik harita, havalimanları, temaslar). Sağ yarı: EFI ve ENG / STOVL / SMS.
- STOVL'da dikey iniş haritası otomatik açılır.
- Üst soldaki ICAWS satırı en öncelikli uyarıyı gösterir (Warning kırmızı, Caution sarı); `+N` bekleyen uyarı sayısı, `[MC]` Master Caution. Onaylamak için satıra dokun veya menüden *Acknowledge Master Caution* seç.
- Temaslar APG-81 radarından gelir: burundan ±60° ve seçili menzil içi. `STBY` modunda temas gösterilmez.
- Alt sıradaki 8 tuş: `BATT`, `IPP`, `START`, `STOVL`, `VL MENU`, `ARM`, `BAY`, `HMDS`. VL menüsünde işlevleri değişir.
- `Ctrl+Y` aynı ekranı 2D pencerede açar.
