// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {Test} from "forge-std/Test.sol";
import {AffiliateSplitter} from "../src/AffiliateSplitter.sol";
import {MockERC20} from "./mocks/MockERC20.sol";
import {RevertingReceiver} from "./mocks/RevertingReceiver.sol";

contract AffiliateSplitterTest is Test {
    event Payout(uint256 indexed splitId, address indexed payee, address token, uint256 amount);
    event PaymentReceived(uint256 indexed splitId, address indexed payer, address indexed token, uint256 total);

    AffiliateSplitter internal splitter;
    address internal alice = address(0xA11CE);
    address internal ref = address(0xBEEF);
    address internal sponsor = address(0x5907507);

    function setUp() public {
        splitter = new AffiliateSplitter();
    }

    function _payees() internal view returns (address[] memory p, uint16[] memory b) {
        p = new address[](2);
        b = new uint16[](2);
        p[0] = alice; b[0] = 9000;
        p[1] = ref;   b[1] = 1000;
    }

    function test_createSplit_storesConfigAndReturnsId() public {
        (address[] memory p, uint16[] memory b) = _payees();
        uint256 id = splitter.createSplit(p, b);
        assertEq(id, 1);
        (address owner, address[] memory gp, uint16[] memory gb) = splitter.getSplit(id);
        assertEq(owner, address(this));
        assertEq(gp[0], alice);
        assertEq(gb[1], 1000);
    }

    function test_createSplit_idsIncrement() public {
        (address[] memory p, uint16[] memory b) = _payees();
        assertEq(splitter.createSplit(p, b), 1);
        assertEq(splitter.createSplit(p, b), 2);
    }

    function test_createSplit_revertsOnBadBpsSum() public {
        address[] memory p = new address[](1);
        uint16[] memory b = new uint16[](1);
        p[0] = alice; b[0] = 9999;
        vm.expectRevert(bytes("BPS must total 10000"));
        splitter.createSplit(p, b);
    }

    function test_createSplit_revertsOnLengthMismatch() public {
        address[] memory p = new address[](2);
        uint16[] memory b = new uint16[](1);
        p[0] = alice; p[1] = ref; b[0] = 10000;
        vm.expectRevert(bytes("Length mismatch"));
        splitter.createSplit(p, b);
    }

    function test_createSplit_revertsOnZeroPayee() public {
        address[] memory p = new address[](1);
        uint16[] memory b = new uint16[](1);
        p[0] = address(0); b[0] = 10000;
        vm.expectRevert(bytes("Zero payee"));
        splitter.createSplit(p, b);
    }

    function test_getSplit_revertsOnUnknownId() public {
        vm.expectRevert(bytes("Split not found"));
        splitter.getSplit(999);
    }

    function test_pay_splitsNativeByBps() public {
        (address[] memory p, uint16[] memory b) = _payees();
        uint256 id = splitter.createSplit(p, b);

        hoax(sponsor, 10 ether);
        splitter.pay{value: 10 ether}(id);

        assertEq(alice.balance, 9 ether);
        assertEq(ref.balance, 1 ether);
        assertEq(splitter.volumeNative(id), 10 ether);
        assertEq(splitter.earnedNative(alice), 9 ether);
        assertEq(splitter.earnedNative(ref), 1 ether);
    }

    function test_pay_dustGoesToLastPayee() public {
        address c = address(0xC0FFEE);
        address[] memory p = new address[](3);
        uint16[] memory b = new uint16[](3);
        p[0] = alice; p[1] = ref; p[2] = c;
        b[0] = 3333; b[1] = 3333; b[2] = 3334;
        uint256 id = splitter.createSplit(p, b);

        hoax(sponsor, 100);
        splitter.pay{value: 100}(id);

        assertEq(alice.balance, 33);
        assertEq(ref.balance, 33);
        assertEq(c.balance, 34);
        assertEq(alice.balance + ref.balance + c.balance, 100);
    }

    function test_pay_revertsOnZeroValue() public {
        (address[] memory p, uint16[] memory b) = _payees();
        uint256 id = splitter.createSplit(p, b);
        vm.expectRevert(bytes("Zero amount"));
        splitter.pay{value: 0}(id);
    }

    function test_pay_revertsOnUnknownSplit() public {
        hoax(sponsor, 1 ether);
        vm.expectRevert(bytes("Split not found"));
        splitter.pay{value: 1 ether}(404);
    }

    function test_payToken_splitsByBps() public {
        (address[] memory p, uint16[] memory b) = _payees();
        uint256 id = splitter.createSplit(p, b);

        MockERC20 token = new MockERC20();
        token.mint(sponsor, 1000 ether);

        vm.startPrank(sponsor);
        token.approve(address(splitter), 1000 ether);
        splitter.payToken(id, address(token), 1000 ether);
        vm.stopPrank();

        assertEq(token.balanceOf(alice), 900 ether);
        assertEq(token.balanceOf(ref), 100 ether);
        assertEq(splitter.earnedToken(alice, address(token)), 900 ether);
        assertEq(splitter.volumeToken(id, address(token)), 1000 ether);
    }

    function test_payToken_revertsWithoutApproval() public {
        (address[] memory p, uint16[] memory b) = _payees();
        uint256 id = splitter.createSplit(p, b);
        MockERC20 token = new MockERC20();
        token.mint(sponsor, 1000 ether);

        vm.prank(sponsor);
        vm.expectRevert();
        splitter.payToken(id, address(token), 1000 ether);
    }

    function test_payToken_revertsOnZeroAmount() public {
        (address[] memory p, uint16[] memory b) = _payees();
        uint256 id = splitter.createSplit(p, b);
        MockERC20 token = new MockERC20();
        vm.expectRevert(bytes("Zero amount"));
        splitter.payToken(id, address(token), 0);
    }

    // --- new coverage ---

    function test_pay_singlePayeeGets100Pct() public {
        address[] memory p = new address[](1);
        uint16[] memory b = new uint16[](1);
        p[0] = alice; b[0] = 10000;
        uint256 id = splitter.createSplit(p, b);

        hoax(sponsor, 5 ether);
        splitter.pay{value: 5 ether}(id);

        assertEq(alice.balance, 5 ether);
        assertEq(splitter.earnedNative(alice), 5 ether);
    }

    function test_pay_revertingPayeeBricksPay() public {
        RevertingReceiver bad = new RevertingReceiver();
        address[] memory p = new address[](2);
        uint16[] memory b = new uint16[](2);
        p[0] = address(bad); b[0] = 9000;
        p[1] = ref;          b[1] = 1000;
        uint256 id = splitter.createSplit(p, b);

        hoax(sponsor, 1 ether);
        vm.expectRevert(bytes("Transfer failed"));
        splitter.pay{value: 1 ether}(id);
    }

    function test_payToken_dustGoesToLastPayee() public {
        address c = address(0xC0FFEE);
        address[] memory p = new address[](3);
        uint16[] memory b = new uint16[](3);
        p[0] = alice; p[1] = ref; p[2] = c;
        b[0] = 3333; b[1] = 3333; b[2] = 3334;
        uint256 id = splitter.createSplit(p, b);

        MockERC20 token = new MockERC20();
        // Use small integer amounts (100 wei-units) so integer-division dust is visible.
        token.mint(sponsor, 100);

        vm.startPrank(sponsor);
        token.approve(address(splitter), 100);
        splitter.payToken(id, address(token), 100);
        vm.stopPrank();

        assertEq(token.balanceOf(alice), 33);
        assertEq(token.balanceOf(ref), 33);
        assertEq(token.balanceOf(c), 34);
        assertEq(token.balanceOf(alice) + token.balanceOf(ref) + token.balanceOf(c), 100);
        assertEq(splitter.volumeToken(id, address(token)), 100);
    }

    function test_pay_emitsPaymentReceivedAndPayoutForAlice() public {
        (address[] memory p, uint16[] memory b) = _payees();
        uint256 id = splitter.createSplit(p, b);

        // Expect alice's Payout event (9 ether of 10 ether at 9000 bps).
        vm.expectEmit(true, true, false, true);
        emit Payout(id, alice, address(0), 9 ether);

        // Expect the PaymentReceived event (all three topics indexed, plus data).
        vm.expectEmit(true, true, true, true);
        emit PaymentReceived(id, sponsor, address(0), 10 ether);

        hoax(sponsor, 10 ether);
        splitter.pay{value: 10 ether}(id);
    }

    function test_createSplit_revertsOnTooManyPayees() public {
        uint256 n = 51;
        address[] memory p = new address[](n);
        uint16[] memory b = new uint16[](n);
        for (uint256 i = 0; i < n; i++) {
            // forge-lint: disable-next-line(unsafe-typecast)
            p[i] = address(uint160(i + 1)); // safe: i <= 50, well within uint160
            b[i] = 1;
        }
        vm.expectRevert(bytes("Too many payees"));
        splitter.createSplit(p, b);
    }

    function test_createSplit_allowsMaxPayees() public {
        uint256 n = 50;
        address[] memory p = new address[](n);
        uint16[] memory b = new uint16[](n);
        for (uint256 i = 0; i < n; i++) {
            // forge-lint: disable-next-line(unsafe-typecast)
            p[i] = address(uint160(i + 1)); // safe: i <= 49, well within uint160
            b[i] = 200; // 50 * 200 = 10000
        }
        uint256 id = splitter.createSplit(p, b);
        assertEq(id, 1);
    }

    function test_createSplit_revertsOnZeroBps() public {
        address[] memory p = new address[](2);
        uint16[] memory b = new uint16[](2);
        p[0] = alice; b[0] = 10000;
        p[1] = ref;   b[1] = 0;
        vm.expectRevert(bytes("Zero bps"));
        splitter.createSplit(p, b);
    }

    function test_payToken_emitsPaymentReceived() public {
        (address[] memory p, uint16[] memory b) = _payees();
        uint256 id = splitter.createSplit(p, b);

        MockERC20 token = new MockERC20();
        token.mint(sponsor, 1000 ether);

        vm.startPrank(sponsor);
        token.approve(address(splitter), 1000 ether);
        vm.stopPrank();

        // payToken emits: Transfer (token approval), then for each payee: Transfer + Payout,
        // then finally PaymentReceived. vm.expectEmit queues must match in emission order.
        // We assert PaymentReceived (splitId, payer, token, total) which fires last and is the
        // primary behavioral assertion. The balance checks below cover per-payee amounts.
        vm.expectEmit(true, true, true, true);
        emit PaymentReceived(id, sponsor, address(token), 1000 ether);

        vm.prank(sponsor);
        splitter.payToken(id, address(token), 1000 ether);

        // Verify per-payee amounts as a complement to the event check.
        assertEq(token.balanceOf(alice), 900 ether);
        assertEq(token.balanceOf(ref), 100 ether);
    }
}
