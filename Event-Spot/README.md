# EventChain: Decentralized Event Management and Ticketing Platform

A comprehensive blockchain-based solution for secure event creation, ticket distribution, ownership management, and attendance verification built on the Stacks blockchain.

## Overview

EventChain enables event organizers to create and manage events while providing attendees with secure, transferable, and verifiable digital tickets. The platform features automated payment processing, secondary market functionality, cryptographic ticket validation, and real-time attendance tracking.

## Features

- **Event Creation & Management**: Create events with detailed information, pricing, and capacity controls
- **Secure Ticket Sales**: Automated payment processing with STX cryptocurrency
- **Secondary Marketplace**: Built-in resale functionality with price controls
- **Cryptographic Validation**: Each ticket includes a unique authentication code
- **Transfer & Gifting**: Transfer tickets between users
- **Attendance Tracking**: Check-in functionality for event organizers
- **Multi-ticket Purchases**: Support for buying multiple tickets in single transactions

## Smart Contract Architecture

### Data Structures

#### Events Database
Stores comprehensive event information including:
- Organizer details
- Event metadata (title, description, venue, date)
- Pricing and capacity information
- Resale permissions and limits
- Active status

#### Tickets Database
Individual ticket records containing:
- Ownership information
- Resale status and pricing
- Usage and check-in status
- Transfer history

#### Supporting Maps
- `organizer-event-count`: Track events created per organizer
- `user-ticket-collections`: Efficient ownership queries
- `ticket-auth-codes`: Cryptographic validation codes

## Error Codes

| Code | Constant | Description |
|------|----------|-------------|
| 100 | ERR-UNAUTHORIZED-ACCESS | User lacks required permissions |
| 101 | ERR-EVENT-NOT-FOUND | Event does not exist |
| 102 | ERR-TICKET-NOT-FOUND | Ticket does not exist |
| 103 | ERR-EVENT-EXPIRED | Event date has passed |
| 104 | ERR-INSUFFICIENT-PAYMENT | Payment amount insufficient |
| 105 | ERR-TICKETS-SOLD-OUT | No tickets available |
| 106 | ERR-TICKET-ALREADY-USED | Ticket already validated |
| 107 | ERR-EVENT-ALREADY-EXISTS | Event ID conflict |
| 108 | ERR-INVALID-PRICE-RANGE | Price outside allowed range |
| 109 | ERR-INVALID-DATE | Event date invalid |
| 110 | ERR-INVALID-QUANTITY | Invalid ticket quantity |
| 111 | ERR-NOT-AVAILABLE-FOR-SALE | Ticket not listed for resale |
| 112 | ERR-SELF-TRANSFER-PROHIBITED | Cannot transfer to self |
| 113 | ERR-ALREADY-CHECKED-IN | Attendee already checked in |
| 114 | ERR-INVALID-INPUT | Input validation failed |

## Public Functions

### Event Management

#### create-event
```clarity
(create-event 
  (title (string-ascii 100))
  (description (string-utf8 500))
  (venue (string-ascii 100))
  (event-date uint)
  (price-per-ticket uint)
  (total-capacity uint)
  (allows-resale bool)
  (max-resale-price uint)
)
```
Creates a new event with comprehensive validation.

**Parameters:**
- `title`: Event name (max 100 characters)
- `description`: Event description (max 500 characters)
- `venue`: Event location (max 100 characters)
- `event-date`: Block height when event occurs
- `price-per-ticket`: Ticket price in microSTX
- `total-capacity`: Maximum number of tickets
- `allows-resale`: Whether resale is permitted
- `max-resale-price`: Maximum resale price limit

**Returns:** Event ID (uint) or error

#### update-event
```clarity
(update-event
  (event-id uint)
  (title (string-ascii 100))
  (description (string-utf8 500))
  (venue (string-ascii 100))
  (event-date uint)
  (is-active bool)
  (allows-resale bool)
  (max-resale-price uint)
)
```
Updates event details. Only callable by event organizer.

#### deactivate-event
```clarity
(deactivate-event (event-id uint))
```
Deactivates an event, preventing further ticket sales.

### Ticket Purchasing

#### buy-ticket
```clarity
(buy-ticket (event-id uint))
```
Purchases a single ticket for the specified event.

**Process:**
1. Validates event status and availability
2. Transfers STX from buyer to organizer
3. Creates ticket record with unique ID
4. Generates cryptographic authentication code
5. Adds ticket to buyer's collection

**Returns:** Ticket ID (uint) or error

#### buy-multiple-tickets
```clarity
(buy-multiple-tickets (event-id uint))
```
Purchases two tickets in a single transaction.

#### buy-group-tickets
```clarity
(buy-group-tickets (event-id uint))
```
Purchases five tickets for group events.

### Secondary Market

#### list-for-resale
```clarity
(list-for-resale (event-id uint) (ticket-id uint) (resale-price uint))
```
Lists a ticket on the secondary marketplace.

**Requirements:**
- Caller must own the ticket
- Event must allow resale
- Price must not exceed maximum resale price
- Ticket must be unused and not checked in

#### remove-from-resale
```clarity
(remove-from-resale (event-id uint) (ticket-id uint))
```
Removes a ticket from the resale marketplace.

#### buy-resale-ticket
```clarity
(buy-resale-ticket (event-id uint) (ticket-id uint))
```
Purchases a ticket from the secondary market.

### Ticket Management

#### transfer-ticket
```clarity
(transfer-ticket (event-id uint) (ticket-id uint) (recipient principal))
```
Transfers ticket ownership as a gift (no payment).

#### validate-ticket
```clarity
(validate-ticket (event-id uint) (ticket-id uint) (auth-code (buff 32)))
```
Validates a ticket using its authentication code. Only callable by event organizer.

#### check-in-attendee
```clarity
(check-in-attendee (event-id uint) (ticket-id uint))
```
Marks an attendee as checked in. Only callable by event organizer.

## Read-Only Functions

### Data Queries

#### get-event-details
```clarity
(get-event-details (event-id uint))
```
Returns complete event information.

#### get-ticket-details
```clarity
(get-ticket-details (event-id uint) (ticket-id uint))
```
Returns complete ticket information.

#### get-user-event-tickets
```clarity
(get-user-event-tickets (owner principal) (event-id uint))
```
Returns list of ticket IDs owned by user for specific event.

#### verify-ownership
```clarity
(verify-ownership (event-id uint) (ticket-id uint) (claimed-owner principal))
```
Verifies ticket ownership and validity.

#### get-available-tickets
```clarity
(get-available-tickets (event-id uint))
```
Returns number of tickets still available for purchase.

#### verify-auth-code
```clarity
(verify-auth-code (event-id uint) (ticket-id uint) (submitted-code (buff 32)))
```
Verifies a ticket's authentication code without marking it as used.

## Configuration Constants

| Constant | Value | Description |
|----------|-------|-------------|
| max-ticket-price | 1,000,000,000 | Maximum ticket price in microSTX |
| max-tickets-per-purchase | 100 | Maximum tickets per transaction |
| max-title-length | 100 | Maximum event title length |
| max-description-length | 500 | Maximum event description length |
| max-venue-length | 100 | Maximum venue name length |
| auth-code-length | 32 | Authentication code length in bytes |

## Security Features

### Access Control
- Event organizers have exclusive rights to manage their events
- Ticket owners control transfer and resale permissions
- Validation functions restricted to event organizers

### Cryptographic Security
- Each ticket includes a unique SHA256 authentication code
- Codes generated using event ID, ticket ID, and block height
- Prevents ticket forgery and unauthorized validation

### Input Validation
- Comprehensive validation for all user inputs
- Price range enforcement
- Date validation (events must be in the future)
- String length limits to prevent overflow

### Transfer Protection
- Self-transfer prohibition
- Used ticket transfer prevention
- Checked-in ticket transfer prevention

## Usage Examples

### Creating an Event
```clarity
(contract-call? .eventchain create-event
  "Summer Music Festival"
  u"Three days of amazing music and food"
  "Central Park"
  u1000000  ;; Block height
  u50000000  ;; 50 STX per ticket
  u1000      ;; 1000 tickets available
  true       ;; Allow resale
  u75000000  ;; Max resale price: 75 STX
)
```

### Buying a Ticket
```clarity
(contract-call? .eventchain buy-ticket u1)
```

### Listing for Resale
```clarity
(contract-call? .eventchain list-for-resale u1 u1 u60000000)
```

### Validating a Ticket
```clarity
(contract-call? .eventchain validate-ticket 
  u1 
  u1 
  0x1234567890abcdef...  ;; 32-byte auth code
)
```

## Deployment Requirements

- Stacks blockchain node access
- Clarity smart contract deployment tools
- STX tokens for gas fees
- Compatible wallet for contract interaction