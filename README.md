# 18 - Stable Coin (Collateralized, DSC Style)

## What Is This Topic?
This is a **collateralized stablecoin**, simplified in the style of Patrick Collins' DSC (Decentralized Stable Coin) project. The idea is simple: a user locks crypto collateral (here, mock WETH) and mints the stablecoin **DSC**, worth one dollar, against it. The system always stays overcollateralized so that the value of DSC remains stable around $1.

## How Does the Contract Work?

- `src/DecentralizedStableCoin.sol` — the ERC20 token (DSC). Only the owner can mint and burn, and the owner is `DSCEngine`. A user cannot mint directly.
- `src/DSCEngine.sol` — the actual brain:
  - `depositCollateral(token, amount)` — lock collateral (an `approve` is required first).
  - `mintDsc(amount)` — mint DSC, but the health factor is checked.
  - `burnDsc(amount)` — burn DSC to reduce your debt.
  - `redeemCollateral(token, amount)` — take your collateral back, as long as the health factor stays healthy.
  - `liquidate(collateral, user, debtToCover)` — if a position's health factor falls below 1, anyone can cover its debt and claim the collateral plus a **10% bonus**.
  - `depositCollateralAndMintDsc` / `redeemCollateralForDsc` — combined shortcuts.
- `src/MockERC20.sol` — mock WETH collateral (free minting for tests).
- `src/MockPriceFeed.sol` — a mock of a Chainlink feed. The price is in USD at 1e18 scale; for example, ETH at $2000 = `2000e18`. Using `setPrice` to drop the price is how liquidation is tested.

### Health Factor
```
healthFactor = (collateralValueUSD * 50% / debtDSC)
```
- The liquidation threshold is **50%**, meaning $200 of collateral supports at most $100 of DSC (200% overcollateralized).
- The minimum health factor is **1e18**. Below that, the position can be liquidated.
- If the debt is zero, the health factor is the maximum (`type(uint256).max`).
- Example: 10 ETH @ $2000 = $20,000 of collateral, $5,000 of DSC minted => HF = 10,000/5,000 = **2e18**.

Custom errors, events, NatSpec comments, and a reentrancy guard are used. There are no external dependencies (OpenZeppelin / forge-std).

## How to Run the Forge Tests
```bash
export PATH="$HOME/.foundry/bin:$PATH"
cd ~/workspace/saylani-assignments/18-stable-coin
forge test -vv
```
Deploy script (local):
```bash
forge script script/DeployDSC.s.sol --rpc-url <RPC_URL> --broadcast --private-key <PRIVATE_KEY>
```

## Viva / Testing Questions and Answers

**1. What is the health factor, and why is falling below 1 dangerous?**
The health factor shows how safe a position is. The formula is `(collateral * 50%) / debt`. Below 1e18, the adjusted value of the collateral is less than the debt and the system is close to becoming undercollateralized, so liquidation is allowed.

**2. Why is the liquidation threshold set at 50%?**
To keep the system 200% overcollateralized. Only $100 of DSC can be minted against $200 of collateral, so even if the price falls by half, DSC remains fully backed. This is the safety buffer.

**3. Why does the liquidator receive a bonus?**
The 10% bonus is an incentive for people to liquidate unhealthy positions immediately and keep the system solvent. Without a bonus, why would anyone spend their own DSC to cover someone else's debt?

**4. Why is the engine the owner of the DSC token? Why can a user not mint directly?**
If users could mint directly, they could create unlimited DSC with no collateral and the peg would break. Only the engine mints, and only after checking the health factor.

**5. Why is the price feed a mock, and what would be used in reality?**
In reality, a Chainlink price feed would be used to provide the real ETH/USD price. With the mock, `setPrice` lets us drop the price in tests and create the liquidation scenario, which cannot be controlled on a real feed.
