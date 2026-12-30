// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

/// @title MockPriceFeed
/// @notice Chainlink price feed ka simple mock. Price 1e18 scale mein USD hai.
/// @dev Masalan ETH = $2000 ho to price = 2000e18. Tests mein setPrice se price gira kar liquidation test hota hai.
contract MockPriceFeed {
    error MockPriceFeed__InvalidPrice();

    event PriceUpdated(int256 newPrice);

    int256 private s_price;

    constructor(int256 initialPrice) {
        if (initialPrice <= 0) revert MockPriceFeed__InvalidPrice();
        s_price = initialPrice;
    }

    function setPrice(int256 newPrice) external {
        if (newPrice <= 0) revert MockPriceFeed__InvalidPrice();
        s_price = newPrice;
        emit PriceUpdated(newPrice);
    }

    /// @notice Chainlink AggregatorV3 jaisa interface (simplified).
    function latestRoundData() external view returns (uint80, int256, uint256, uint256, uint80) {
        return (0, s_price, 0, block.timestamp, 0);
    }

    function getPrice() external view returns (int256) {
        return s_price;
    }
}
