// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

/// @title DecentralizedStableCoin (DSC)
/// @author Kabeer - Saylani Blockchain Bootcamp
/// @notice Collateralized stablecoin token. Sirf owner (DSCEngine) mint/burn kar sakta hai.
/// @dev Patrick Collins DSC style simplified. Koi external dependency nahi, ERC20 khud likha hai.
contract DecentralizedStableCoin {
    error DecentralizedStableCoin__NotOwner();
    error DecentralizedStableCoin__ZeroAddress();
    error DecentralizedStableCoin__ZeroAmount();
    error DecentralizedStableCoin__BurnAmountExceedsBalance();
    error DecentralizedStableCoin__InsufficientBalance();
    error DecentralizedStableCoin__InsufficientAllowance();

    event Transfer(address indexed from, address indexed to, uint256 value);
    event Approval(address indexed owner, address indexed spender, uint256 value);
    event OwnershipTransferred(address indexed previousOwner, address indexed newOwner);

    string public constant name = "DecentralizedStableCoin";
    string public constant symbol = "DSC";
    uint8 public constant decimals = 18;

    uint256 public totalSupply;
    address public owner;

    mapping(address => uint256) public balanceOf;
    mapping(address => mapping(address => uint256)) public allowance;

    modifier onlyOwner() {
        if (msg.sender != owner) revert DecentralizedStableCoin__NotOwner();
        _;
    }

    constructor() {
        owner = msg.sender;
        emit OwnershipTransferred(address(0), msg.sender);
    }

    function transferOwnership(address newOwner) external onlyOwner {
        if (newOwner == address(0)) revert DecentralizedStableCoin__ZeroAddress();
        emit OwnershipTransferred(owner, newOwner);
        owner = newOwner;
    }

    /// @notice Sirf engine mint karega jab user collateral deposit karke DSC mangega.
    function mint(address to, uint256 amount) external onlyOwner returns (bool) {
        if (to == address(0)) revert DecentralizedStableCoin__ZeroAddress();
        if (amount == 0) revert DecentralizedStableCoin__ZeroAmount();
        totalSupply += amount;
        balanceOf[to] += amount;
        emit Transfer(address(0), to, amount);
        return true;
    }

    /// @notice Engine user ke DSC jala kar debt kam karta hai. Engine pehle DSC apne paas transfer karta hai.
    function burn(uint256 amount) external onlyOwner {
        if (amount == 0) revert DecentralizedStableCoin__ZeroAmount();
        if (balanceOf[msg.sender] < amount) revert DecentralizedStableCoin__BurnAmountExceedsBalance();
        balanceOf[msg.sender] -= amount;
        totalSupply -= amount;
        emit Transfer(msg.sender, address(0), amount);
    }

    function transfer(address to, uint256 amount) external returns (bool) {
        _transfer(msg.sender, to, amount);
        return true;
    }

    function approve(address spender, uint256 amount) external returns (bool) {
        if (spender == address(0)) revert DecentralizedStableCoin__ZeroAddress();
        allowance[msg.sender][spender] = amount;
        emit Approval(msg.sender, spender, amount);
        return true;
    }

    function transferFrom(address from, address to, uint256 amount) external returns (bool) {
        uint256 allowed = allowance[from][msg.sender];
        if (allowed != type(uint256).max) {
            if (allowed < amount) revert DecentralizedStableCoin__InsufficientAllowance();
            allowance[from][msg.sender] = allowed - amount;
        }
        _transfer(from, to, amount);
        return true;
    }

    function _transfer(address from, address to, uint256 amount) internal {
        if (to == address(0)) revert DecentralizedStableCoin__ZeroAddress();
        if (balanceOf[from] < amount) revert DecentralizedStableCoin__InsufficientBalance();
        balanceOf[from] -= amount;
        balanceOf[to] += amount;
        emit Transfer(from, to, amount);
    }
}
