# 📚 Interactive Story NFT Series

A revolutionary blockchain-based storytelling platform where NFT holders actively shape the narrative through democratic voting and earn revenue based on their participation! 🗳️✨

## 🎯 Overview

The Interactive Story NFT Series is a Clarity smart contract that creates a unique ecosystem where:
- 🎨 **Story-based NFTs** represent ownership in an evolving narrative
- 🗳️ **Community voting** determines story direction at key chapters
- 💰 **Revenue sharing** rewards active participants based on voting engagement
- 📖 **Collaborative storytelling** emerges from collective decision-making

## 🚀 Key Features

### 🎭 NFT Minting
- Mint unique story NFTs with custom titles
- Each NFT grants voting rights for story chapters
- Secure ownership tracking and transfer capabilities

### 📝 Chapter Management
- Story creators can add new chapters with multiple choice options
- Time-limited voting periods for each chapter
- Automatic vote tallying and winner determination

### 🗳️ Democratic Voting System
- NFT holders vote on story direction using their token weight
- One NFT = one vote (multiple NFTs = more voting power)
- Prevents double voting per chapter

### 💎 Revenue Sharing
- Mint fees are collected in a revenue pool
- Revenue distributed proportionally based on voting participation
- Higher participation = larger revenue share

## 🛠️ Contract Functions

### Public Functions

#### `mint-nft`
```clarity
(mint-nft recipient title)
```
Mint a new story NFT for the specified recipient with a custom title.

#### `create-chapter`
```clarity
(create-chapter title description options voting-duration)
```
Create a new story chapter with voting options (owner only).

#### `vote-on-chapter`
```clarity
(vote-on-chapter chapter-id option)
```
Vote on a story chapter using your NFT voting weight.

#### `finalize-chapter`
```clarity
(finalize-chapter chapter-id)
```
Finalize voting results and determine the winning option (owner only).

#### `claim-revenue-share`
```clarity
(claim-revenue-share)
```
Claim your proportional share of the revenue pool based on voting participation.

#### `transfer-nft`
```clarity
(transfer-nft token-id sender recipient)
```
Transfer an NFT to another address.

### Read-Only Functions

#### `get-token-owner`
```clarity
(get-token-owner token-id)
```
Get the owner of a specific NFT.

#### `get-chapter`
```clarity
(get-chapter chapter-id)
```
Get details about a specific story chapter.

#### `get-user-voting-participation`
```clarity
(get-user-voting-participation user)
```
Get a user's total voting participation score.

#### `get-user-revenue-share`
```clarity
(get-user-revenue-share user)
```
Calculate a user's claimable revenue share.

## 🎮 Usage Examples

### 1. Minting Your First Story NFT 🎨
```clarity
(contract-call? .Interactive-story-NFT-series mint-nft 'SP2J6ZY48GV1EZ5V2V5RB9MP66SW86PYKKNRV9EJ7 "Hero's Journey")
```

### 2. Creating a Story Chapter 📚
```clarity
(contract-call? .Interactive-story-NFT-series create-chapter 
    "The Crossroads" 
    "Our hero stands before two paths..."
    (list "Take the forest path" "Cross the river" "Rest at the inn" "Return home")
    u144) ;; 144 blocks voting period
```

### 3. Voting on Story Direction 🗳️
```clarity
(contract-call? .Interactive-story-NFT-series vote-on-chapter u1 u0) ;; Vote for option 0
```

### 4. Claiming Revenue Share 💰
```clarity
(contract-call? .Interactive-story-NFT-series claim-revenue-share)
```

## 🔧 Setup Instructions

1. **Install Clarinet** 📦
   ```bash
   npm install -g @hirosystems/clarinet-cli
   ```

2. **Initialize Project** 🚀
   ```bash
   clarinet new my-story-nft
   cd my-story-nft
   ```

3. **Deploy Contract** 🌐
   ```bash
   clarinet deploy
   ```

4. **Run Tests** ✅
   ```bash
   clarinet test
   ```

## 🎯 Revenue Model

The contract implements a fair revenue sharing mechanism:

1. **Revenue Collection** 💵: Mint fees are collected in a central pool
2. **Participation Tracking** 📊: Each vote increases your participation score
3. **Proportional Distribution** ⚖️: Revenue share = (Your Participation / Total Participation) × Revenue Pool
4. **Claiming Rewards** 🎁: Users can claim their earned share at any time

## 🔒 Security Features

- **Owner Controls** 👑: Only contract owner can create chapters and finalize results
- **Vote Prevention** 🚫: Users cannot vote twice on the same chapter
- **Time Locks** ⏰: Voting periods are strictly enforced
- **Safe Transfers** 🔐: Secure NFT ownership and transfer mechanisms

## 🌟 Future Enhancements

- 🎨 Rich metadata support with IPFS integration
- 🏆 Achievement system for active participants
- 🔄 Chapter branching for complex narratives
- 📱 Frontend interface for easier interaction
- 🎵 Multi-media chapter content support

## 📄 License

This project is open source and available under the MIT License.

---

Built with ❤️ on the Stacks blockchain using Clarity smart contracts! 🚀
