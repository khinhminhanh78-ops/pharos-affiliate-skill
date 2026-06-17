# Pharos Affiliate Split Skill — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build and ship a Pharos Skill — a Solidity affiliate/revenue-share splitter contract plus the `SKILL.md`/reference package — that an AI agent drives in natural language, deployed and verified on Pharos Atlantic testnet.

**Architecture:** A single `AffiliateSplitter` contract holds immutable N-way split configs (payees + basis points summing to 10000). `pay` (native PHRS) and `payToken` (ERC-20) distribute funds directly to each payee on receipt — no custody — emit per-payee `Payout` events, and accumulate on-chain earnings/volume counters. The Skill package (`SKILL.md` + `references/affiliate-split.md`) maps natural-language intents to exact `cast`/`forge` commands so an agent can run it.

**Tech Stack:** Solidity ^0.8.20, Foundry (`forge`/`cast`), OpenZeppelin (`ReentrancyGuard`, `SafeERC20`, `ERC20`).

---

## File Structure

- `foundry.toml` — Foundry config + remappings
- `src/AffiliateSplitter.sol` — the contract (only production file)
- `test/AffiliateSplitter.t.sol` — Foundry tests
- `test/mocks/MockERC20.sol` — mintable ERC-20 used by token tests + demo token
- `SKILL.md` — Capability Index (agent entry point)
- `references/affiliate-split.md` — per-capability command specs
- `assets/affiliate-split/AffiliateSplitter.sol` — required copy of the contract

The contract is small and single-responsibility, so it stays in one file. Tests live beside it.

---

## Toolset primer (the engineer may not know Foundry)

- `forge build` compiles; `forge test` runs Solidity tests in `test/`; test contracts inherit `forge-std/Test.sol` (`assertEq`, `vm.expectRevert`, `vm.deal`, `vm.prank`, `hoax`).
- `cast send` sends a transaction; `cast call` reads a view function; `cast logs` reads events.
- Foundry does **not** read `$PRIVATE_KEY` automatically — every write command passes `--private-key $PRIVATE_KEY` explicitly.
- After deploying, wait `sleep 10` before `forge verify-contract` (indexer delay).

---

### Task 1: Foundry project setup

**Files:**
- Create: `foundry.toml`
- Create: `.env.example`

- [ ] **Step 1: Confirm Foundry is installed**

Run: `which forge && forge --version`
Expected: a path and a version string. If missing, run `curl -L https://foundry.paradigm.xyz | bash && foundryup`.

- [ ] **Step 2: Initialize Foundry in place (repo already exists)**

The project dir already has `.git`, `src/`, `test/`, `references/`, `assets/`. Initialize forge without overwriting and install deps:

```bash
cd /Users/l/Desktop/Claude/pharos-affiliate-skill
forge init --force --no-commit --no-git .
rm -f src/Counter.sol test/Counter.t.sol script/Counter.s.sol
forge install OpenZeppelin/openzeppelin-contracts --no-commit
```

- [ ] **Step 3: Write `foundry.toml`**

```toml
[profile.default]
src = "src"
out = "out"
libs = ["lib"]
test = "test"
solc = "0.8.20"
optimizer = true
optimizer_runs = 200
remappings = [
    "@openzeppelin/=lib/openzeppelin-contracts/",
    "forge-std/=lib/forge-std/src/",
]
```

- [ ] **Step 4: Write `.env.example`**

```bash
# Pharos Atlantic testnet — read exact values from the Skill Engine's assets/networks.json
RPC=https://testnet.dplabs-internal.com
PRIVATE_KEY=0xyour_test_key_never_commit_the_real_one
```

> Note: confirm the Atlantic `RPC` URL and chain id from the Pharos Skill Engine `assets/networks.json` (or docs.pharos.xyz Network page) before deploying in Task 7. The value above is a starting guess.

- [ ] **Step 5: Verify the toolchain compiles the empty project**

Run: `forge build`
Expected: `Compiling ...` then no errors (nothing to compile yet beyond libs is fine).

- [ ] **Step 6: Commit**

```bash
git add foundry.toml .env.example .gitignore
git commit -m "chore: foundry setup + OpenZeppelin"
```

---

### Task 2: MockERC20 test helper

**Files:**
- Create: `test/mocks/MockERC20.sol`

- [ ] **Step 1: Write the mock**

```solidity
// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {ERC20} from "@openzeppelin/contracts/token/ERC20/ERC20.sol";

contract MockERC20 is ERC20 {
    constructor() ERC20("Mock USDC", "mUSDC") {
        _mint(msg.sender, 1_000_000 ether);
    }

    function mint(address to, uint256 amount) external {
        _mint(to, amount);
    }
}
```

- [ ] **Step 2: Compile**

Run: `forge build`
Expected: compiles clean.

- [ ] **Step 3: Commit**

```bash
git add test/mocks/MockERC20.sol
git commit -m "test: add MockERC20 helper"
```

---

### Task 3: `createSplit` + `getSplit` (TDD)

**Files:**
- Test: `test/AffiliateSplitter.t.sol`
- Create: `src/AffiliateSplitter.sol`

- [ ] **Step 1: Write failing tests**

```solidity
// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {Test} from "forge-std/Test.sol";
import {AffiliateSplitter} from "../src/AffiliateSplitter.sol";

contract AffiliateSplitterTest is Test {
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
}
```

- [ ] **Step 2: Run tests, verify they fail**

Run: `forge test --match-contract AffiliateSplitterTest -vv`
Expected: FAIL — `AffiliateSplitter` source does not exist / functions undefined.

- [ ] **Step 3: Write minimal contract (create + getSplit only)**

```solidity
// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";

/// @title AffiliateSplitter — on-chain affiliate/revenue-share settlement for Pharos.
contract AffiliateSplitter is ReentrancyGuard {
    struct Split {
        address owner;
        address[] payees;
        uint16[] bps;
        bool exists;
    }

    mapping(uint256 => Split) internal splits;
    uint256 public nextSplitId = 1;

    event SplitCreated(uint256 indexed splitId, address indexed owner, address[] payees, uint16[] bps);

    function createSplit(address[] calldata payees, uint16[] calldata bps)
        external
        returns (uint256 splitId)
    {
        require(payees.length == bps.length, "Length mismatch");
        require(payees.length > 0, "No payees");
        uint256 sum;
        for (uint256 i = 0; i < payees.length; i++) {
            require(payees[i] != address(0), "Zero payee");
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
}
```

- [ ] **Step 4: Run tests, verify they pass**

Run: `forge test --match-contract AffiliateSplitterTest -vv`
Expected: all 6 tests PASS.

- [ ] **Step 5: Commit**

```bash
git add src/AffiliateSplitter.sol test/AffiliateSplitter.t.sol
git commit -m "feat: createSplit + getSplit with validation"
```

---

### Task 4: `pay` native PHRS distribution + earnings tracking (TDD)

**Files:**
- Modify: `test/AffiliateSplitter.t.sol` (add tests)
- Modify: `src/AffiliateSplitter.sol`

- [ ] **Step 1: Add failing tests**

Append these functions inside `AffiliateSplitterTest`:

```solidity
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
        // 3-way split that does not divide evenly: 3333/3333/3334
        address c = address(0xC0FFEE);
        address[] memory p = new address[](3);
        uint16[] memory b = new uint16[](3);
        p[0] = alice; p[1] = ref; p[2] = c;
        b[0] = 3333; b[1] = 3333; b[2] = 3334;
        uint256 id = splitter.createSplit(p, b);

        hoax(sponsor, 100); // 100 wei, indivisible by 3333
        splitter.pay{value: 100}(id);

        // floor(100*3333/10000)=33 each for first two; remainder to last payee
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
```

- [ ] **Step 2: Run, verify fail**

Run: `forge test --match-test test_pay -vv`
Expected: FAIL — `pay`, `volumeNative`, `earnedNative` undefined.

- [ ] **Step 3: Add native pay + counters to the contract**

Add these state vars below `nextSplitId`:

```solidity
    mapping(uint256 => uint256) public volumeNative;
    mapping(address => uint256) public earnedNative;
```

Add these events below `SplitCreated`:

```solidity
    event PaymentReceived(uint256 indexed splitId, address indexed payer, address indexed token, uint256 total);
    event Payout(uint256 indexed splitId, address indexed payee, address token, uint256 amount);
```

Add the function:

```solidity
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
```

- [ ] **Step 4: Run, verify pass**

Run: `forge test --match-test test_pay -vv`
Expected: all pay tests PASS. Then `forge test -vv` — everything green.

- [ ] **Step 5: Commit**

```bash
git add src/AffiliateSplitter.sol test/AffiliateSplitter.t.sol
git commit -m "feat: native PHRS split with dust handling + earnings tracking"
```

---

### Task 5: `payToken` ERC-20 distribution + token earnings (TDD)

**Files:**
- Modify: `test/AffiliateSplitter.t.sol`
- Modify: `src/AffiliateSplitter.sol`

- [ ] **Step 1: Add failing tests**

Add the import at the top of the test file (below the existing imports):

```solidity
import {MockERC20} from "./mocks/MockERC20.sol";
```

Append inside `AffiliateSplitterTest`:

```solidity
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
        vm.expectRevert(); // SafeERC20 / allowance revert
        splitter.payToken(id, address(token), 1000 ether);
    }

    function test_payToken_revertsOnZeroAmount() public {
        (address[] memory p, uint16[] memory b) = _payees();
        uint256 id = splitter.createSplit(p, b);
        MockERC20 token = new MockERC20();
        vm.expectRevert(bytes("Zero amount"));
        splitter.payToken(id, address(token), 0);
    }
```

- [ ] **Step 2: Run, verify fail**

Run: `forge test --match-test test_payToken -vv`
Expected: FAIL — `payToken`, `earnedToken`, `volumeToken` undefined.

- [ ] **Step 3: Add token path to the contract**

Add the import at the top (below the `ReentrancyGuard` import):

```solidity
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {SafeERC20} from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
```

Add `using SafeERC20 for IERC20;` as the first line inside the contract body.

Add these state vars below `earnedNative`:

```solidity
    mapping(address => mapping(address => uint256)) public earnedToken; // payee => token => lifetime
    mapping(uint256 => mapping(address => uint256)) public volumeToken; // splitId => token => volume
```

Add the function:

```solidity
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
```

- [ ] **Step 4: Run, verify pass**

Run: `forge test -vv`
Expected: every test PASS (create, pay, payToken).

- [ ] **Step 5: Confirm clean build (no warnings)**

Run: `forge build`
Expected: compiles with no warnings.

- [ ] **Step 6: Commit**

```bash
git add src/AffiliateSplitter.sol test/AffiliateSplitter.t.sol
git commit -m "feat: ERC-20 payToken via SafeERC20 + token earnings tracking"
```

---

### Task 6: Skill package — `SKILL.md`, reference, asset copy

**Files:**
- Create: `SKILL.md`
- Create: `references/affiliate-split.md`
- Create: `assets/affiliate-split/AffiliateSplitter.sol` (copy)

- [ ] **Step 1: Copy the contract into assets (engine requires the copy)**

```bash
cp src/AffiliateSplitter.sol assets/affiliate-split/AffiliateSplitter.sol
```

- [ ] **Step 2: Write `SKILL.md`**

```markdown
# Affiliate Split Skill (Pharos)

On-chain affiliate / revenue-share settlement. A creator registers an immutable
N-way payout config (payees + basis points). Anyone pays into it with native PHRS
or an ERC-20; the contract splits the payment directly to each payee, emits
per-payee events, and tracks lifetime earnings on-chain.

## Prerequisites
- Foundry installed (`which cast`). If missing: `curl -L https://foundry.paradigm.xyz | bash && foundryup`.
- `export PRIVATE_KEY=0x...` and `export RPC=<atlantic rpc>` (see assets/networks.json).
- Foundry never auto-reads `$PRIVATE_KEY`; pass `--private-key $PRIVATE_KEY` on every write.

## Deployed contract
- Atlantic testnet address: `<filled in Task 7>`

## Capability Index
| User Need | Capability | Reference |
|---|---|---|
| "set up a revenue share / build an affiliate split for me + a referrer / create a payout config 90/10" | Create split | references/affiliate-split.md#create-split |
| "pay N PHRS to split #id / send a payment and split it" | Pay native | references/affiliate-split.md#pay-native |
| "pay N <token> to split #id / pay 100 USDC and split it" | Pay ERC-20 | references/affiliate-split.md#pay-token |
| "show split #id / who gets paid and what share" | Read split | references/affiliate-split.md#get-split |
| "how much has <addr> earned / what is split #id total volume" | Earnings query | references/affiliate-split.md#earnings |
| "show payouts / payment history for split #id" | Event log | references/affiliate-split.md#events |
| "deploy / verify the affiliate splitter" | Deploy & verify | references/affiliate-split.md#deploy-verify |

## Write pre-check sequence (enforced before any tx)
1. `$PRIVATE_KEY` set.
2. Target address is 42-char `0x...`.
3. `$RPC` passed explicitly.
4. Sender balance sufficient (`cast balance $FROM --ether --rpc-url $RPC`).
```

- [ ] **Step 3: Write `references/affiliate-split.md`**

Use this exact content (anchors must match the SKILL.md table):

````markdown
# Affiliate Split — Command Reference

All write commands require `--rpc-url $RPC --private-key $PRIVATE_KEY`. Wait `sleep 10`
after deploy before verifying (indexer delay).

## create-split
Create an immutable N-way split. `bps` are basis points and MUST total 10000.

**Command**
```bash
cast send $SPLITTER "createSplit(address[],uint16[])" "[$PAYEE_A,$PAYEE_B]" "[9000,1000]" \
  --rpc-url $RPC --private-key $PRIVATE_KEY
```
**Parameters**
| Name | Type | Notes |
|---|---|---|
| payees | address[] | no zero address |
| bps | uint16[] | same length as payees; sum == 10000 |

**Output parsing:** read the new `splitId` from the `SplitCreated` event in the receipt:
```bash
cast receipt <txhash> --rpc-url $RPC | grep -A2 SplitCreated
```
Or read `cast call $SPLITTER "nextSplitId()(uint256)" --rpc-url $RPC` before/after (id = value before the call).

**Errors**
| Message | Cause |
|---|---|
| Length mismatch | payees.length != bps.length |
| No payees | empty arrays |
| Zero payee | a payee is 0x0 |
| BPS must total 10000 | bps do not sum to 10000 |

**Agent steps:** 1) run write pre-checks; 2) send; 3) parse splitId from event; 4) print explorer link.

## pay-native
Pay native PHRS into a split; distributed instantly by bps (dust to last payee).
```bash
cast send $SPLITTER "pay(uint256)" $SPLIT_ID --value 10ether \
  --rpc-url $RPC --private-key $PRIVATE_KEY
```
**Errors:** `Split not found` (bad id), `Zero amount` (no value), `Transfer failed` (payee rejected funds).
**Agent steps:** 1) pre-checks incl. balance >= value+gas; 2) send; 3) show `Payout` events as the breakdown.

## pay-token
Pay an ERC-20 into a split. Approve first.
```bash
cast send $TOKEN "approve(address,uint256)" $SPLITTER 1000ether --rpc-url $RPC --private-key $PRIVATE_KEY
cast send $SPLITTER "payToken(uint256,address,uint256)" $SPLIT_ID $TOKEN 1000ether \
  --rpc-url $RPC --private-key $PRIVATE_KEY
```
**Errors:** `Split not found`, `Zero amount`; allowance/balance failures bubble up from SafeERC20.
**Agent steps:** 1) approve; 2) payToken; 3) show `Payout` events.

## get-split
```bash
cast call $SPLITTER "getSplit(uint256)(address,address[],uint16[])" $SPLIT_ID --rpc-url $RPC
```
Returns owner, payees, bps. Error: `Split not found`.

## earnings
```bash
cast call $SPLITTER "earnedNative(address)(uint256)" $PAYEE --rpc-url $RPC
cast call $SPLITTER "volumeNative(uint256)(uint256)" $SPLIT_ID --rpc-url $RPC
cast call $SPLITTER "earnedToken(address,address)(uint256)" $PAYEE $TOKEN --rpc-url $RPC
cast call $SPLITTER "volumeToken(uint256,address)(uint256)" $SPLIT_ID $TOKEN --rpc-url $RPC
```

## events
```bash
cast logs --address $SPLITTER "Payout(uint256,address,address,uint256)" --rpc-url $RPC
cast logs --address $SPLITTER "PaymentReceived(uint256,address,address,uint256)" --rpc-url $RPC
```

## deploy-verify
```bash
forge create src/AffiliateSplitter.sol:AffiliateSplitter --rpc-url $RPC --private-key $PRIVATE_KEY
sleep 10
forge verify-contract <address> src/AffiliateSplitter.sol:AffiliateSplitter \
  --rpc-url $RPC --verifier blockscout --verifier-url https://atlantic.pharosscan.xyz/api
```
(Confirm the exact verifier flags from the Pharos docs Network/Block Explorer page.)
````

- [ ] **Step 4: Commit**

```bash
git add SKILL.md references/affiliate-split.md assets/affiliate-split/AffiliateSplitter.sol
git commit -m "docs: SKILL.md + affiliate-split reference + asset copy"
```

---

### Task 7: Deploy, verify, and demo on Atlantic testnet

**Files:** none (operational). Requires a funded testnet key.

- [ ] **Step 1: Configure env**

```bash
cp .env.example .env   # edit with a REAL test key + confirmed RPC; .env is gitignored
export $(grep -v '^#' .env | xargs)
```
Confirm the Atlantic `RPC` and chain id against the Skill Engine `assets/networks.json` / docs.pharos.xyz. Get testnet PHRS from the Pharos faucet.

- [ ] **Step 2: Run the full test suite once more**

Run: `forge test -vv`
Expected: all green.

- [ ] **Step 3: Deploy**

```bash
forge create src/AffiliateSplitter.sol:AffiliateSplitter --rpc-url $RPC --private-key $PRIVATE_KEY
```
Record the `Deployed to:` address as `$SPLITTER`.

- [ ] **Step 4: Verify (after delay)**

```bash
sleep 10
forge verify-contract $SPLITTER src/AffiliateSplitter.sol:AffiliateSplitter \
  --rpc-url $RPC --verifier blockscout --verifier-url https://atlantic.pharosscan.xyz/api
```
Expected: green verified badge on `atlantic.pharosscan.xyz`.

- [ ] **Step 5: Deploy the demo token + run the demo flow**

```bash
forge create test/mocks/MockERC20.sol:MockERC20 --rpc-url $RPC --private-key $PRIVATE_KEY   # -> $TOKEN
# 1) create split: Alice 90% / referrer 10%
cast send $SPLITTER "createSplit(address[],uint16[])" "[$ALICE,$REF]" "[9000,1000]" --rpc-url $RPC --private-key $PRIVATE_KEY
# 2) pay 1 PHRS, check Payout events
cast send $SPLITTER "pay(uint256)" 1 --value 1ether --rpc-url $RPC --private-key $PRIVATE_KEY
# 3) pay 100 mUSDC
cast send $TOKEN "approve(address,uint256)" $SPLITTER 100ether --rpc-url $RPC --private-key $PRIVATE_KEY
cast send $SPLITTER "payToken(uint256,address,uint256)" 1 $TOKEN 100ether --rpc-url $RPC --private-key $PRIVATE_KEY
# 4) earnings
cast call $SPLITTER "earnedNative(address)(uint256)" $ALICE --rpc-url $RPC
```

- [ ] **Step 6: Fill the deployed address into SKILL.md and commit**

Edit `SKILL.md` "Deployed contract" line with `$SPLITTER` + explorer URL.

```bash
git add SKILL.md
git commit -m "docs: record deployed Atlantic testnet address"
```

- [ ] **Step 7: Final acceptance check**

- `forge test` all green; `forge build` no warnings.
- Contract verified (green badge) on `atlantic.pharosscan.xyz`.
- Each Capability Index row runs end-to-end via `cast`.

---

## Self-Review (completed by author)

- **Spec coverage:** createSplit/pay/payToken/getSplit/earnings/events/verify all have tasks (3–7); ERC-20 + N-way bps + immutability + dust-to-last-payee + earnings highlight all covered; demo narrative = Task 7 Step 5; tests = Tasks 3–5; deploy+verify = Task 7. ✅
- **Placeholders:** the only deferred values are the deployed address (intentionally filled in Task 7) and the exact RPC/verifier flags (flagged to confirm from networks.json — a real action, not a vague instruction). No "TODO/handle edge cases". ✅
- **Type consistency:** `createSplit(address[],uint16[])`, `pay(uint256)`, `payToken(uint256,address,uint256)`, `getSplit(uint256)`, and mappings `volumeNative`/`earnedNative`/`earnedToken`/`volumeToken` are identical across contract, tests, and reference. ✅
