// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {DecentralizedStableCoin} from "../src/DecentralizedStableCoin.sol";
import {DSCEngine} from "../src/DSCEngine.sol";
import {MockERC20} from "../src/MockERC20.sol";
import {MockPriceFeed} from "../src/MockPriceFeed.sol";

interface Vm {
    function prank(address) external;
    function startPrank(address) external;
    function stopPrank() external;
    function deal(address, uint256) external;
    function expectRevert(bytes4) external;
    function expectRevert(bytes calldata) external;
    function warp(uint256) external;
    function sign(uint256, bytes32) external returns (uint8, bytes32, bytes32);
    function addr(uint256) external returns (address);
}

/// @notice DSCEngine tests - Patrick Collins style, bina forge-std ke.
contract DSCEngineTest {
    Vm internal constant vm = Vm(address(uint160(uint256(keccak256("hevm cheat code")))));

    DecentralizedStableCoin internal dsc;
    DSCEngine internal engine;
    MockERC20 internal weth;
    MockPriceFeed internal ethFeed;

    address internal USER = address(0xA11CE);
    address internal LIQUIDATOR = address(0xB0B);
    uint256 internal constant ETH_PRICE = 2000e18; // $2000
    uint256 internal constant AMOUNT_COLLATERAL = 10 ether;
    uint256 internal constant STARTING_BALANCE = 100 ether;

    function setUp() public {
        weth = new MockERC20("Wrapped Ether", "WETH");
        ethFeed = new MockPriceFeed(int256(ETH_PRICE));
        dsc = new DecentralizedStableCoin();

        address[] memory tokens = new address[](1);
        address[] memory feeds = new address[](1);
        tokens[0] = address(weth);
        feeds[0] = address(ethFeed);
        engine = new DSCEngine(tokens, feeds, address(dsc));
        dsc.transferOwnership(address(engine));

        weth.mint(USER, STARTING_BALANCE);
        weth.mint(LIQUIDATOR, STARTING_BALANCE);
    }

    // ---------- helpers ----------
    function assertEq(uint256 a, uint256 b, string memory m) internal pure {
        require(a == b, m);
    }

    function assertTrue(bool c, string memory m) internal pure {
        require(c, m);
    }

    function _depositAndMint(address user, uint256 collateral, uint256 mintAmount) internal {
        vm.startPrank(user);
        weth.approve(address(engine), collateral);
        engine.depositCollateral(address(weth), collateral);
        if (mintAmount > 0) engine.mintDsc(mintAmount);
        vm.stopPrank();
    }

    // ---------- price / value ----------
    function testGetUsdValue() public view {
        // 15 ETH * $2000 = $30,000
        assertEq(engine.getUsdValue(address(weth), 15 ether), 30_000e18, "usd value ghalat");
    }

    function testGetTokenAmountFromUsd() public view {
        // $100 / $2000 = 0.05 ETH
        assertEq(engine.getTokenAmountFromUsd(address(weth), 100e18), 0.05 ether, "token amount ghalat");
    }

    // ---------- deposit ----------
    function testDepositCollateralUpdatesBalance() public {
        vm.startPrank(USER);
        weth.approve(address(engine), AMOUNT_COLLATERAL);
        engine.depositCollateral(address(weth), AMOUNT_COLLATERAL);
        vm.stopPrank();
        assertEq(engine.getCollateralBalanceOfUser(USER, address(weth)), AMOUNT_COLLATERAL, "collateral balance");
        assertEq(weth.balanceOf(address(engine)), AMOUNT_COLLATERAL, "engine weth balance");
        (uint256 minted, uint256 value) = engine.getAccountInformation(USER);
        assertEq(minted, 0, "minted zero hona chahiye");
        assertEq(value, 20_000e18, "10 ETH = $20000");
    }

    function testDepositZeroReverts() public {
        vm.prank(USER);
        vm.expectRevert(DSCEngine.DSCEngine__NeedsMoreThanZero.selector);
        engine.depositCollateral(address(weth), 0);
    }

    function testDepositUnallowedTokenReverts() public {
        MockERC20 fake = new MockERC20("Fake", "FAKE");
        fake.mint(USER, 10 ether);
        vm.startPrank(USER);
        fake.approve(address(engine), 1 ether);
        vm.expectRevert(DSCEngine.DSCEngine__TokenNotAllowed.selector);
        engine.depositCollateral(address(fake), 1 ether);
        vm.stopPrank();
    }

    // ---------- mint + health factor ----------
    function testMintDscWithinHealthFactor() public {
        // 10 ETH = $20000, threshold 50% => max $10000 DSC. $5000 mint => HF = 10000/5000 = 2e18
        _depositAndMint(USER, AMOUNT_COLLATERAL, 5000e18);
        assertEq(dsc.balanceOf(USER), 5000e18, "dsc balance");
        assertEq(engine.getHealthFactor(USER), 2e18, "health factor 2 hona chahiye");
    }

    function testMintTooMuchBreaksHealthFactorReverts() public {
        vm.startPrank(USER);
        weth.approve(address(engine), AMOUNT_COLLATERAL);
        engine.depositCollateral(address(weth), AMOUNT_COLLATERAL);
        // $10001 > $10000 limit
        vm.expectRevert(
            abi.encodeWithSelector(DSCEngine.DSCEngine__BreaksHealthFactor.selector, uint256(999900009999000099))
        );
        engine.mintDsc(10001e18);
        vm.stopPrank();
    }

    function testHealthFactorZeroDebtIsMax() public {
        _depositAndMint(USER, AMOUNT_COLLATERAL, 0);
        assertEq(engine.getHealthFactor(USER), type(uint256).max, "zero debt HF max");
        assertEq(engine.calculateHealthFactor(0, 100e18), type(uint256).max, "calculate HF zero debt");
        // $200 collateral, $100 debt, 50% threshold => HF 1e18 bilkul border par
        assertEq(engine.calculateHealthFactor(100e18, 200e18), 1e18, "HF border");
    }

    function testOnlyEngineCanMintDscDirectly() public {
        vm.prank(USER);
        vm.expectRevert(DecentralizedStableCoin.DecentralizedStableCoin__NotOwner.selector);
        dsc.mint(USER, 100e18);
    }

    // ---------- burn / redeem ----------
    function testBurnDscReducesDebt() public {
        _depositAndMint(USER, AMOUNT_COLLATERAL, 5000e18);
        vm.startPrank(USER);
        dsc.approve(address(engine), 2000e18);
        engine.burnDsc(2000e18);
        vm.stopPrank();
        (uint256 minted,) = engine.getAccountInformation(USER);
        assertEq(minted, 3000e18, "debt kam hona chahiye");
        assertEq(dsc.balanceOf(USER), 3000e18, "dsc balance kam");
        assertEq(dsc.totalSupply(), 3000e18, "supply kam");
    }

    function testRedeemCollateral() public {
        _depositAndMint(USER, AMOUNT_COLLATERAL, 1000e18);
        vm.prank(USER);
        engine.redeemCollateral(address(weth), 2 ether);
        assertEq(weth.balanceOf(USER), STARTING_BALANCE - 8 ether, "weth wapas mila");
        assertEq(engine.getCollateralBalanceOfUser(USER, address(weth)), 8 ether, "collateral 8 reh gaya");
    }

    function testRedeemTooMuchBreaksHealthFactorReverts() public {
        // 10 ETH, $9000 debt. 9 ETH redeem => $2000 collateral, adjusted $1000, HF=1000/9000 <1
        _depositAndMint(USER, AMOUNT_COLLATERAL, 9000e18);
        vm.prank(USER);
        vm.expectRevert(
            abi.encodeWithSelector(DSCEngine.DSCEngine__BreaksHealthFactor.selector, uint256(111111111111111111))
        );
        engine.redeemCollateral(address(weth), 9 ether);
    }

    function testRedeemCollateralForDscFullExit() public {
        _depositAndMint(USER, AMOUNT_COLLATERAL, 5000e18);
        vm.startPrank(USER);
        dsc.approve(address(engine), 5000e18);
        engine.redeemCollateralForDsc(address(weth), AMOUNT_COLLATERAL, 5000e18);
        vm.stopPrank();
        assertEq(weth.balanceOf(USER), STARTING_BALANCE, "sara weth wapas");
        assertEq(dsc.balanceOf(USER), 0, "dsc zero");
        (uint256 minted, uint256 value) = engine.getAccountInformation(USER);
        assertEq(minted, 0, "debt zero");
        assertEq(value, 0, "collateral value zero");
    }

    // ---------- liquidation ----------
    function testLiquidateHealthyPositionReverts() public {
        _depositAndMint(USER, AMOUNT_COLLATERAL, 5000e18);
        _depositAndMint(LIQUIDATOR, AMOUNT_COLLATERAL, 5000e18);
        vm.startPrank(LIQUIDATOR);
        dsc.approve(address(engine), 1000e18);
        vm.expectRevert(DSCEngine.DSCEngine__HealthFactorOk.selector);
        engine.liquidate(address(weth), USER, 1000e18);
        vm.stopPrank();
    }

    function testLiquidationAfterPriceDropWithBonus() public {
        // USER: 10 ETH @ $2000, mint 9000 DSC (HF = 10000/9000 = 1.11)
        _depositAndMint(USER, AMOUNT_COLLATERAL, 9000e18);
        // LIQUIDATOR apni position se DSC le leta hai price girne se pehle
        _depositAndMint(LIQUIDATOR, 20 ether, 9000e18);

        // Price $2000 -> $1000. USER collateral $10000, adjusted $5000, HF=5000/9000=0.555 <1
        ethFeed.setPrice(1000e18);
        assertTrue(engine.getHealthFactor(USER) < 1e18, "HF 1 se neeche hona chahiye");

        uint256 liquidatorWethBefore = weth.balanceOf(LIQUIDATOR);
        uint256 debtToCover = 4500e18; // aadha debt
        vm.startPrank(LIQUIDATOR);
        dsc.approve(address(engine), debtToCover);
        engine.liquidate(address(weth), USER, debtToCover);
        vm.stopPrank();

        // $4500 / $1000 = 4.5 ETH + 10% bonus 0.45 = 4.95 ETH liquidator ko
        assertEq(weth.balanceOf(LIQUIDATOR) - liquidatorWethBefore, 4.95 ether, "bonus ke saath collateral");
        (uint256 mintedAfter,) = engine.getAccountInformation(USER);
        assertEq(mintedAfter, 4500e18, "user debt aadha reh gaya");
        assertEq(engine.getCollateralBalanceOfUser(USER, address(weth)), 10 ether - 4.95 ether, "user collateral kam");
        // Naya HF: collateral 5.05 ETH * $1000 = $5050, adjusted $2525, debt $4500 => 0.561 > 0.555 improved
        assertTrue(engine.getHealthFactor(USER) > 555555555555555555, "HF improve hona chahiye");
    }

    function testDepositAndMintInOneTx() public {
        vm.startPrank(USER);
        weth.approve(address(engine), AMOUNT_COLLATERAL);
        engine.depositCollateralAndMintDsc(address(weth), AMOUNT_COLLATERAL, 1000e18);
        vm.stopPrank();
        assertEq(dsc.balanceOf(USER), 1000e18, "ek tx mein mint");
        assertEq(engine.getCollateralBalanceOfUser(USER, address(weth)), AMOUNT_COLLATERAL, "ek tx mein deposit");
    }
}
