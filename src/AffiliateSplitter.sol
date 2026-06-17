// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {SafeERC20} from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";

/// @title AffiliateSplitter — on-chain affiliate/revenue-share settlement for Pharos.
contract AffiliateSplitter is ReentrancyGuard {
    using SafeERC20 for IERC20;

    struct Split {
        address owner;
        address[] payees;
        uint16[] bps;
        bool exists;
    }

    uint256 public constant MAX_PAYEES = 50;

    mapping(uint256 => Split) internal splits;
    uint256 public nextSplitId = 1;

    mapping(uint256 => uint256) public volumeNative;
    mapping(address => uint256) public earnedNative;
    mapping(address => mapping(address => uint256)) public earnedToken;
    mapping(uint256 => mapping(address => uint256)) public volumeToken;

    event SplitCreated(uint256 indexed splitId, address indexed owner, address[] payees, uint16[] bps);
    event PaymentReceived(uint256 indexed splitId, address indexed payer, address indexed token, uint256 total);
    event Payout(uint256 indexed splitId, address indexed payee, address token, uint256 amount);

    function createSplit(address[] calldata payees, uint16[] calldata bps)
        external
        returns (uint256 splitId)
    {
        require(payees.length == bps.length, "Length mismatch");
        require(payees.length > 0, "No payees");
        require(payees.length <= MAX_PAYEES, "Too many payees");
        uint256 sum;
        for (uint256 i = 0; i < payees.length; i++) {
            require(payees[i] != address(0), "Zero payee");
            require(bps[i] > 0, "Zero bps");
            sum += bps[i];
        }
        require(sum == 10000, "BPS must total 10000");

        splitId = nextSplitId++;
        splits[splitId] = Split({owner: msg.sender, payees: payees, bps: bps, exists: true});
        emit SplitCreated(splitId, msg.sender, payees, bps);
    }

    function getSplit(uint256 splitId)
        external
        view
        returns (address owner, address[] memory payees, uint16[] memory bps)
    {
        Split storage s = splits[splitId];
        require(s.exists, "Split not found");
        return (s.owner, s.payees, s.bps);
    }

    function pay(uint256 splitId) external payable nonReentrant {
        Split storage s = splits[splitId];
        require(s.exists, "Split not found");
        require(msg.value > 0, "Zero amount");

        uint256 distributed;
        uint256 n = s.payees.length;
        for (uint256 i = 0; i < n; i++) {
            uint256 amount = i == n - 1 ? msg.value - distributed : (msg.value * s.bps[i]) / 10000;
            distributed += amount;
            earnedNative[s.payees[i]] += amount;
            (bool ok, ) = s.payees[i].call{value: amount}("");
            require(ok, "Transfer failed");
            emit Payout(splitId, s.payees[i], address(0), amount);
        }
        volumeNative[splitId] += msg.value;
        emit PaymentReceived(splitId, msg.sender, address(0), msg.value);
    }

    function payToken(uint256 splitId, address token, uint256 amount) external nonReentrant {
        Split storage s = splits[splitId];
        require(s.exists, "Split not found");
        require(amount > 0, "Zero amount");

        uint256 distributed;
        uint256 n = s.payees.length;
        for (uint256 i = 0; i < n; i++) {
            uint256 share = i == n - 1 ? amount - distributed : (amount * s.bps[i]) / 10000;
            distributed += share;
            earnedToken[s.payees[i]][token] += share;
            IERC20(token).safeTransferFrom(msg.sender, s.payees[i], share);
            emit Payout(splitId, s.payees[i], token, share);
        }
        volumeToken[splitId][token] += amount;
        emit PaymentReceived(splitId, msg.sender, token, amount);
    }
}
