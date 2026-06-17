# Affiliate Split Skill (Pharos)

On-chain affiliate / revenue-share settlement. A creator registers an immutable
N-way payout config (payees + basis points). Anyone pays into it with native PHRS
or an ERC-20; the contract splits the payment directly to each payee, emits
per-payee events, and tracks lifetime earnings on-chain.

## Prerequisites
- Foundry installed (`which cast`). If missing: `curl -L https://foundry.paradigm.xyz | bash && foundryup`.
- `export PRIVATE_KEY=0x...` and `export RPC=https://atlantic.dplabs-internal.com` (Atlantic testnet, chain id 688689, symbol PHRS, explorer https://atlantic.pharosscan.xyz/).
- Foundry never auto-reads `$PRIVATE_KEY`; pass `--private-key $PRIVATE_KEY` on every write.

## Deployed contract
- Atlantic testnet address: `0xE50D8f15573501D3A7C0Be433F11A6cE0C97b449` (verified)
- Explorer: https://atlantic.pharosscan.xyz/address/0xE50D8f15573501D3A7C0Be433F11A6cE0C97b449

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
