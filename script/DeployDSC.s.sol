// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {DecentralizedStableCoin} from "../src/DecentralizedStableCoin.sol";
import {DSCEngine} from "../src/DSCEngine.sol";
import {MockERC20} from "../src/MockERC20.sol";
import {MockPriceFeed} from "../src/MockPriceFeed.sol";

interface Vm {
    function startBroadcast() external;
    function stopBroadcast() external;
}

/// @title DeployDSC
/// @notice Local deploy: mock WETH, mock price feed ($2000), DSC, engine. DSC ownership engine ko de di jati hai.
/// @dev Chalana: forge script script/DeployDSC.s.sol --rpc-url <RPC> --broadcast --private-key <KEY>
contract DeployDSC {
    Vm internal constant vm = Vm(address(uint160(uint256(keccak256("hevm cheat code")))));

    function run() external returns (DecentralizedStableCoin, DSCEngine, MockERC20, MockPriceFeed) {
        vm.startBroadcast();
        MockERC20 weth = new MockERC20("Wrapped Ether", "WETH");
        MockPriceFeed ethFeed = new MockPriceFeed(2000e18);
        DecentralizedStableCoin dsc = new DecentralizedStableCoin();

        address[] memory tokens = new address[](1);
        address[] memory feeds = new address[](1);
        tokens[0] = address(weth);
        feeds[0] = address(ethFeed);

        DSCEngine engine = new DSCEngine(tokens, feeds, address(dsc));
        dsc.transferOwnership(address(engine));
        vm.stopBroadcast();
        return (dsc, engine, weth, ethFeed);
    }
}
