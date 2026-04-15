# Minty Tickets

## Overview

Minty Tickets is an AI-powered NFT event ticketing system built on Ethereum-compatible chains using ERC721. It is designed to reduce ticket reselling by enforcing soulbound ticket behavior, controlled check-in flows, and structured event ticket tiers.

The contract enables event organizers to create events with multiple ticket tiers, sell NFT-based tickets, manage check-ins, and withdraw earnings securely. It also supports AI-assisted metadata updates, signature-based verification, and optional off-chain ticket syncing.

---

## Key Features

### Event Creation
- Organizers can create events with:
  - Name and metadata
  - Start and end timestamps
  - Maximum ticket supply
  - Multiple ticket tiers (price + supply per tier)
- Each event tracks:
  - Total tickets sold
  - Tier-level sales and limits

---

### Ticket Minting
- Users can purchase tickets directly using ETH.
- Each ticket is an ERC721 NFT.
- Includes:
  - Tier-based pricing
  - Platform fee (configurable, default 3%)
  - Refund of excess payment
- Enforces:
  - One ticket per user per event
  - Event and tier supply limits
  - Event must be active

---

### Soulbound Design
- Tickets are non-transferable.
- Transfers are blocked at the contract level using `_update` override.
- Prevents secondary market resale.

---

### Check-In System

The contract supports multiple check-in methods:

#### 1. Organizer Check-In
- Event organizers or assigned check-in managers can mark tickets as attended.
- Check-in opens 10 hours before event start.

#### 2. Signature-Based Check-In
- Uses ECDSA signature verification.
- Prevents replay attacks via nonce tracking.
- Requires:
  - Valid owner signature
  - Expiration timestamp
  - Unique nonce

#### 3. Offline Sync Check-In
- Allows batch syncing of check-ins performed off-chain.
- Only organizer or check-in manager can execute.

---

### Ticket Burning
- Users can burn their tickets after the event ends.
- Requires:
  - Caller must own the NFT
  - Event must have ended
- Cleans up internal mappings.

---

### Revenue Model

The contract splits ticket revenue into:
- Organizer earnings (base ticket price)
- Protocol fees (percentage fee on each ticket)

### Withdrawals
- Organizers can withdraw their earnings.
- Contract owner can withdraw accumulated fees.

---

### AI & Metadata System
- Supports AI-controlled metadata updates via `aiSigner`.
- Ticket metadata is stored as CID and served via decentralized storage gateway.
- Event metadata includes image and off-chain references.

---

### Security Features

- Reentrancy protection on all financial operations.
- Pausable contract functionality.
- Nonce-based replay protection for signatures.
- Strict event and ticket validation checks.
- Soulbound enforcement for all NFTs.
- Access control for sensitive operations.

---

## Data Structures

### Event
- id
- organizer
- name
- metadataCid
- startTime
- endTime
- ticket tiers (price, supply, sold)
- maxTickets
- soldTickets
- imageURI
- merkleRoot
- acceptsOffchainTickets

### Ticket
- eventId
- ticketType
- metadataCid
- checkedIn status
- mint timestamp

### TicketTier
- price
- maxSupply
- sold

---

## Core Functions

### createEvent
Creates a new event with multiple ticket tiers.

### buyTicket
Mints a ticket NFT to a buyer after payment validation.

### burnTicket
Allows users to burn their ticket after event completion.

### organizerCheckIn
Marks tickets as attended by organizer or manager.

### checkIn
Signature-based verification check-in system.

### syncOfflineCheckIns
Batch updates check-in records.

### withdrawOrganizerFunds
Withdraws organizer earnings.

### withdrawFees
Withdraws protocol fees (owner only).

### setFees
Updates platform fee (max 20%).

### setAiSigner
Updates AI metadata signer.

### updateMerkleRoot
Updates event whitelist root (organizer or owner).

### updateTicketMetadata
Updates ticket metadata CID (AI or owner only).

---

## Soulbound Mechanism

Transfers are disabled by overriding `_update`:

- Any attempt to transfer an existing ticket reverts with:
  - `TicketIsSoulBound`

This ensures tickets remain permanently tied to the original owner.

---

## Token URI

Ticket metadata is served via:
https://indexer-storage-testnet-standard.0g.ai/file/{metadataCid}

---

## Events Emitted

- EventCreated
- TicketMinted
- TicketCheckedIn
- TicketBurned
- Withdrawal
- MetadataUpdated
- MerkleRootUpdated
- AiSignerUpdated
- CheckInManagerUpdated

---

## Error Handling

The contract uses custom errors for gas efficiency, including:
- InvalidEvent
- InvalidTicket
- InsufficientFunds
- EventHasEnded
- TicketIsSoldOut
- MustBeTicketOwner
- NonceUsed
- Expired
- TicketIsSoulBound

---

## License

MIT