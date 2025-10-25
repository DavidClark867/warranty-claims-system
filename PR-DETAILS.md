## Overview

This PR introduces a blockchain-based warranty claims system built on the Stacks blockchain using Clarity smart contracts. The implementation provides a complete solution for managing product warranties from registration through claims resolution.

## Changes

### Smart Contracts

#### warranty-registry.clar (290 lines)
A comprehensive warranty registry contract that handles:
- **Warranty Registration**: Register new product warranties with detailed terms, coverage information, and proof of purchase
- **Lifecycle Management**: Track warranty status, expiration dates, and active coverage
- **Transferability**: Enable warranty transfers when products are resold to secondary buyers
- **Extensions**: Support for extending warranty coverage with additional duration
- **Manufacturer Registry**: Maintain verified manufacturer information
- **User Portfolio**: Track all warranties owned by each user with indexed access

Key Features:
- Automatic warranty ID generation
- Proof of purchase hash storage for verification
- Comprehensive warranty terms storage (defects covered, exclusions, claim procedures)
- Active/inactive status management
- Extended warranty tracking with cost and timestamp
- Read-only functions for querying warranty details and validity

#### claims-processor.clar (408 lines)
An automated claims processing contract that manages:
- **Claim Filing**: Submit warranty claims with defect descriptions and resolution estimates
- **Evidence Management**: Upload photo/video evidence with hash-based verification
- **Status Tracking**: Track claims through pending, review, approved, rejected, and completed states
- **Automated Validation**: Validate claims against warranty terms
- **Resolution Types**: Support repair, replacement, refund, and store credit resolutions
- **Claim History**: Maintain complete audit trail of all claim actions
- **Manufacturer Integration**: Route claims to appropriate manufacturers with full documentation

Key Features:
- Multi-evidence upload support per claim
- Comprehensive claim status workflow
- Resolution details tracking (refund amounts, replacement products, service providers)
- User and manufacturer claim indexing
- Complete history tracking with timestamps and actor information
- Read-only functions for comprehensive claim data access

### Technical Details

**Data Structures:**
- Maps for warranties, claims, evidence, history, and resolutions
- Indexed user and manufacturer lookups for efficient querying
- Optional fields for flexible resolution handling
- Nonce-based ID generation for unique identifiers

**Security Features:**
- Authorization checks for warranty owners and manufacturers
- Validation of claim status transitions
- Prevention of duplicate actions on resolved claims
- Hash-based proof verification

**Standards Compliance:**
- No cross-contract calls (self-contained contracts)
- No trait usage (standalone implementations)
- Clean Clarity syntax following best practices
- Proper error handling with descriptive error codes

## Testing

Both contracts pass `clarinet check` validation with proper syntax. The contracts include:
- 13 error constants across both contracts for comprehensive error handling
- Private helper functions for authorization and status checks
- Public functions for all core operations
- Read-only functions for data access

## Benefits

**For Consumers:**
- Never lose warranty documentation
- Quick claim filing with mobile evidence upload
- Real-time claim status tracking
- Automated expiration reminders
- Warranty portability for resale

**For Manufacturers:**
- Automated claim validation
- Reduced customer service overhead
- Complete claim history for quality insights
- Fraud prevention through immutable records
- Efficient resolution processing

**For Retailers:**
- Streamlined point-of-sale warranty registration
- Enhanced customer experience
- Extended warranty marketplace opportunities
- Digital transformation of warranty processes

## Configuration

Updated `Clarinet.toml` to include both contracts with proper deployment configuration for devnet, testnet, and mainnet.
