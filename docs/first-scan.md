# Check a flip without spending gold

[Українською](first-scan-uk.md) · [Install Forever Flip](../README.md#installation) · [Discord](https://discord.gg/4GCQkCXE2S)

Watch either 25-second example on your phone. Both clips have captions and use sample data.

- [Which lot fits a 50 silver budget?](https://raw.githubusercontent.com/ErorNya/ForeverFlip/main/.github/assets/tutorials/compare-two-flips-en.mp4)
- [How to check a stack before you confirm](https://raw.githubusercontent.com/ErorNya/ForeverFlip/main/.github/assets/tutorials/check-price-en.mp4)

If you use WowUp, the [repository link](https://github.com/ErorNya/ForeverFlip) is the address
to use for a GitHub install. The [release metadata](https://github.com/ErorNya/ForeverFlip/releases/download/v3.7.0/release.json)
points both WoW Forever and Retail to the same addon ZIP. You can skip the Windows app.

Open the auction house, choose **Expert mode** and click **Full scan**. Open **Deals**.
You can check every number here without clicking **Buy**. The examples below use sample data
from the Forever Flip 0x37 simulator.

If **Resale** is empty, check **To vendor** or come back after another scan. It takes several
observations to estimate what sells. The timer on **Full scan** shows when you can scan again.
You can leave Sync off.

## Which lot would you choose?

![Heavy Hide and Wool Cloth in the Resale table](../.github/assets/screenshots/deals.png)

| What the example shows | Heavy Hide | Wool Cloth |
|---|---:|---:|
| Units in the lot | 12 | 80 |
| Cost of the whole lot | 67s 20c | 24s |
| Estimated profit on the whole lot | 27s 45c | 17s 60c |
| Est./day | 18.9 | 257.1 |
| Old one-unit estimate in the screenshot | 56% | 53% |

Heavy Hide offers 9s 85c more profit if everything sells at the suggested price. It also ties up
43s 20c more gold. With only 50s to spend, you could afford the wool and still keep 26s.

**Est./day** estimates how many units move near the proposed price across the auction house.
**Sale chance** estimates whether the whole quantity sells at that price. For example, 40% for
80 wool means buyers take all 80 in about 40 out of 100 comparable cases. Some of the wool may
still sell in the remaining cases. The forecast covers 24 hours on WoW Forever and 48 hours on Retail.

The screenshot above shows the 0x38 one-unit estimate. The current addon uses the full quantity. Run **Full scan** to see the estimate for
your quantity and the cheaper lots left after your purchase.
Right-click an item to see its price history.

## Check the live price

Select a row and click **Check price**. If the lot is gone or the price has changed, review
the new offer. You can stop here. **Ready** means the offer passed a price check. A buyer
for your resale may still take days to appear.

![Illustrated price check and quote for a stack](../.github/assets/screenshots/deals-check-buy.gif)

For the stack in this example, 695 units at 13 copper each cost **90s 35c**. On a button marked
**Buy (2 clicks)**, the first click requests a quote. Read the total before clicking **Confirm**.
Other purchases can complete on the first click. Use **Check price** for a preview.

## Prefer the old tab?

Open **Settings → Interface**, choose **Classic 3.5** and type `/reload`.
For a smaller window, try **Simple mode** on the same page.

![The layout controls under Settings and Interface](../.github/assets/screenshots/settings.png)

If a price looks wrong, use `/ff bug`. Review the report before sharing it with the
[maintainer](https://github.com/ErorNya/ForeverFlip/issues/new/choose).
Include the item, stack size and price you saw.

[How the estimates work](how-it-works.md) · [Buying guide](user-guide.md#buying) · [Get Forever Flip](https://www.curseforge.com/wow/addons/foreverflip)

AI tools helped write this guide and the addon.
