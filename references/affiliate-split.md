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
| payees | address[] | no zero address; max 50 payees |
| bps | uint16[] | same length as payees; each bps must be > 0; sum == 10000 |

**Output parsing:** read the new `splitId` from the `SplitCreated` event in the receipt:
```bash
cast receipt <txhash> --rpc-url $RPC | grep -A2 SplitCreated
```
Or read `cast call $SPLITTER "nextSplitId()(uint256)" --rpc-url $RPC` before the call (the new id equals the value read before sending).

**Errors**
| Message | Cause |
|---|---|
| Length mismatch | payees.length != bps.length |
| No payees | empty arrays |
| Too many payees | more than 50 payees |
| Zero payee | a payee is 0x0 |
| Zero bps | a payee has 0 basis points |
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
Atlantic testnet: RPC `https://atlantic.dplabs-internal.com`, chain id `688689`, explorer `https://atlantic.pharosscan.xyz/`.
```bash
forge create src/AffiliateSplitter.sol:AffiliateSplitter \
  --rpc-url $RPC --private-key $PRIVATE_KEY --broadcast
sleep 10
forge verify-contract <address> src/AffiliateSplitter.sol:AffiliateSplitter \
  --chain-id 688689 \
  --verifier blockscout \
  --verifier-url https://api.socialscan.io/pharos-atlantic-testnet/v1/explorer/command_api/contract
```
(`forge create` needs `--broadcast` to actually send. No constructor args — the contract's constructor is empty.)
