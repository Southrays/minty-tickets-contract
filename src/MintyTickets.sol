// SPDX-License-Identifier: MIT
pragma solidity ^0.8.30;

import {ERC721} from "@openzeppelin/contracts/token/ERC721/ERC721.sol";
import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";
import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import {Pausable} from "@openzeppelin/contracts/utils/Pausable.sol";
import {ECDSA} from "@openzeppelin/contracts/utils/cryptography/ECDSA.sol";
import {MessageHashUtils} from "@openzeppelin/contracts/utils/cryptography/MessageHashUtils.sol";

/**
 * @title Minty Tickets
 * @author Southrays
 * @notice AI-Powered Intelligent NFT Event Infrastructure on 0G
 * @dev Optimized for deployment safety & gas efficiency
 * This contracts helps to reduce event ticket reselling
 */
contract MintyTickets is ERC721, Ownable, ReentrancyGuard, Pausable {
    using ECDSA for bytes32;
    using MessageHashUtils for bytes32;

    ///////////////////////////
    /////     Errors     /////
    /////////////////////////
    error InvalidSigner();
    error InvalidEventTime();
    error InvalidTicket();
    error TicketsMustBeMoreThanZero();
    error TicketIsSoulBound();
    error MustBeEventOrganizer();
    error InvalidEvent();
    error InactiveEvent();
    error EventHasEnded();
    error EventIsSoldOut();
    error TicketIsSoldOut();
    error InsufficientFunds();
    error WithdrawFailed();
    error AllTicketTypesMustHavePrices();
    error YouHaveAlreadyBoughtTickets();
    error YouHaveReachedYourPurchasingLimit();
    error YouHaveAlreadyCheckedIn();
    error Expired();
    error lengthVerificationMismatch();
    error BatchIsTooLong();
    error NoRoot();
    error MustBeContractOwner();
    error RefundFailed();
    error RiskyTicket();
    error NonceUsed();
    error MustBeTicketOwner();
    error EventHasNotStarted();
    error EventHasNotEnded();
    error EventTicketsHaveBeenSold();
    error TierSupplyExceedsTotalEventSupply();
    error FeeExceedsLimit();

    ///////////////////////////
    /////     Events     /////
    /////////////////////////
    event EventCreated(uint256 indexed eventId, address indexed organizer, uint256 ticketTiers);
    event TicketMinted(uint256 indexed tokenId, uint256 indexed eventId, uint256 ticketType, address buyer);
    event TicketCheckedIn(uint256 indexed tokenId, uint256 indexed eventId);
    event Withdrawal(address withdrawer, uint256 amount);
    event MetadataUpdated(uint256 indexed tokenId, string newCid);
    event MerkleRootUpdated(uint256 indexed eventId, bytes32 root);
    event AiSignerUpdated(address newSigner);
    event TicketBurned(uint256 indexed tokenId, uint256 indexed eventId, address indexed owner);
    event CheckInManagerUpdated(address indexed organizer, address indexed manager, bool status);

    /////////////////////////////////////
    /////     Type Declarations    /////
    ///////////////////////////////////
    struct Ticket {
        uint256 eventId;
        uint256 ticketType;
        string metadataCid;
        bool checkedIn;
        uint256 mintTime;
    }

    struct TicketTier {
        uint256 price;
        uint256 maxSupply;
        uint256 sold;
    }

    struct Event {
        uint256 id;
        address organizer;
        string name;
        string metadataCid;
        uint256 startTime;
        uint256 endTime;
        TicketTier[] ticketTiers;
        uint256 maxTickets;
        uint256 soldTickets;
        string imageURI;
        bytes32 merkleRoot;
        bool acceptsOffchainTickets;
    }

    struct CreateEventParams {
        string name;
        string metadataCid;
        uint256 startTime;
        uint256 endTime;
        uint256 maxTickets;
        string imageURI;
        bool acceptsOffchainTickets;
    }

    //////////////////////////////
    /////     Variables     /////
    ////////////////////////////
    uint256 public constant MAX_RISK_SCORE = 100;
    uint256 public constant RISK_THRESHOLD = 70;
    uint256 public constant LOYALTY_PER_ATTENDANCE = 10;
    uint256 public s_ticketFee = 3;
    uint256 private s_feesBalance;

    address public aiSigner;

    uint256 private s_nextTokenId = 1;
    uint256 private s_nextEventId = 1;
    uint256 private s_totalTicketsSold;

    mapping(uint256 => Event) public events;
    mapping(uint256 => Ticket) public tickets;
    mapping(address => mapping(uint256 => uint256)) public s_userEventTicket;
    mapping(address => uint256) s_organizerBalance;
    mapping(address => uint256[]) private s_userTickets;
    mapping(address => uint256[]) private s_organizerEvents;
    mapping(address => mapping(address => bool)) private s_checkInManagers;

    mapping(bytes32 nonce => bool isNonceUsed) public usedNonces;

    ////////////////////////////////
    /////     Constructor     /////
    //////////////////////////////
    constructor(address _aiSigner) ERC721("Minty Ticket", "MTY") Ownable(msg.sender) {
        if (_aiSigner == address(0)) revert InvalidSigner();
        aiSigner = _aiSigner;
    }

    ///////////////////////////////////////
    /////     Receive & Fallback     /////
    /////////////////////////////////////
    // reverts all misdirected payments
    receive() external payable {
        revert InvalidEvent();
    }

    fallback() external payable {
        revert InvalidEvent();
    }

    ///////////////////////////////////////
    /////     External Functions     /////
    /////////////////////////////////////
    // This function creates new events
    function createEvent(CreateEventParams calldata params, uint256[] calldata prices, uint256[] calldata supplies)
        external
        whenNotPaused
        returns (uint256)
    {
        if (params.startTime < block.timestamp) revert InvalidEventTime();
        if (params.endTime < params.startTime) revert InvalidEventTime();
        if (params.maxTickets == 0) revert TicketsMustBeMoreThanZero();
        if (prices.length == 0) revert TicketsMustBeMoreThanZero();
        if (prices.length != supplies.length) revert lengthVerificationMismatch();

        uint256 eventId = s_nextEventId++;

        s_organizerEvents[msg.sender].push(eventId);

        Event storage newEvent = events[eventId];

        newEvent.id = eventId;
        newEvent.organizer = msg.sender;
        newEvent.name = params.name;
        newEvent.metadataCid = params.metadataCid;
        newEvent.startTime = params.startTime;
        newEvent.endTime = params.endTime;
        newEvent.maxTickets = params.maxTickets;
        newEvent.soldTickets = 0;
        newEvent.imageURI = params.imageURI;
        newEvent.merkleRoot = bytes32(0);
        newEvent.acceptsOffchainTickets = params.acceptsOffchainTickets;

        uint256 totalTierSupply;

        for (uint256 i = 0; i < prices.length; i++) {
            if (supplies[i] == 0) revert TicketsMustBeMoreThanZero();

            if (totalTierSupply + supplies[i] > params.maxTickets) {
                revert TierSupplyExceedsTotalEventSupply();
            }

            totalTierSupply += supplies[i];

            newEvent.ticketTiers.push(TicketTier({price: prices[i], maxSupply: supplies[i], sold: 0}));
        }

        emit EventCreated(eventId, msg.sender, prices.length);
        return eventId;
    }

    // This function allows users to buy tickets
    function buyTicket(uint256 _eventId, uint256 _ticketType, string calldata _ticketMetaCid)
        external
        payable
        nonReentrant
        whenNotPaused
        returns (uint256)
    {
        if (_eventId == 0 || _eventId >= s_nextEventId) revert InvalidEvent();
        Event storage evt = events[_eventId];
        uint256 endTime = evt.endTime;
        if (_ticketType >= evt.ticketTiers.length) revert InvalidTicket();
        if (block.timestamp >= endTime) revert EventHasEnded();

        TicketTier storage tier = evt.ticketTiers[_ticketType];
        if (tier.sold >= tier.maxSupply) revert TicketIsSoldOut();

        uint256 basePrice = tier.price;
        uint256 ticketFee = (basePrice * s_ticketFee) / 100;
        uint256 ticketPrice = basePrice + ticketFee;

        if (evt.soldTickets >= evt.maxTickets) revert EventIsSoldOut();
        if (msg.value < ticketPrice) revert InsufficientFunds();
        if (s_userEventTicket[msg.sender][_eventId] != 0) revert YouHaveAlreadyBoughtTickets();

        uint256 tokenId = s_nextTokenId++;
        _safeMint(msg.sender, tokenId);

        tickets[tokenId] = Ticket({
            eventId: _eventId,
            ticketType: _ticketType,
            metadataCid: _ticketMetaCid,
            checkedIn: false,
            mintTime: block.timestamp
        });

        if (msg.value > ticketPrice) {
            (bool success,) = payable(msg.sender).call{value: msg.value - ticketPrice}("");
            if (!success) revert RefundFailed();
        }

        evt.soldTickets++;
        tier.sold++;
        s_userEventTicket[msg.sender][_eventId] = tokenId;
        s_userTickets[msg.sender].push(tokenId);
        s_totalTicketsSold++;

        s_organizerBalance[evt.organizer] += basePrice;
        s_feesBalance += ticketFee;

        emit TicketMinted(tokenId, _eventId, _ticketType, msg.sender);
        return tokenId;
    }

    // This function allows users to burn their Tickets
    // Tickets can only be burnt by the owner
    // Tickets can only be burnt after the event
    function burnTicket(uint256 tokenId) external {
        if (tokenId == 0 || tokenId >= s_nextTokenId) revert InvalidTicket();
        if (_ownerOf(tokenId) != msg.sender) revert MustBeTicketOwner();

        Ticket storage tkt = tickets[tokenId];
        uint256 evId = tkt.eventId;

        if (block.timestamp <= events[evId].endTime) revert EventHasNotEnded();

        uint256[] storage arr = s_userTickets[msg.sender];
        for (uint256 i = 0; i < arr.length; i++) {
            if (arr[i] == tokenId) {
                arr[i] = arr[arr.length - 1];
                arr.pop();
                break;
            }
        }

        delete s_userEventTicket[msg.sender][evId];
        _burn(tokenId);
        delete tickets[tokenId];
        emit TicketBurned(tokenId, evId, msg.sender);
    }

    /// @notice Allows organizer OR their check-in manager to check in a ticket
    function organizerCheckIn(uint256 tokenId) external whenNotPaused {
        if (tokenId == 0 || tokenId >= s_nextTokenId) revert InvalidTicket();

        uint256 evId = tickets[tokenId].eventId;
        if (evId == 0 || evId >= s_nextEventId) revert InvalidEvent();
        Event storage ev = events[evId];

        if (msg.sender != ev.organizer && !s_checkInManagers[ev.organizer][msg.sender]) revert InvalidSigner();
        if (tickets[tokenId].checkedIn) revert YouHaveAlreadyCheckedIn();

        uint256 checkInStart = ev.startTime - 10 hours;
        if (block.timestamp < checkInStart) revert EventHasNotStarted();
        tickets[tokenId].checkedIn = true;
        emit TicketCheckedIn(tokenId, evId);
    }

    // This function checks in users who have valid tickets for an event
    function checkIn(uint256 tokenId, bytes32 nonce, uint256 expiration, bytes calldata signature)
        external
        nonReentrant
        whenNotPaused
    {
        if (usedNonces[nonce]) revert NonceUsed();
        if (block.timestamp > expiration) revert Expired();
        if (tokenId == 0 || tokenId >= s_nextTokenId) revert InvalidTicket();

        address ownerAddr = ownerOf(tokenId);
        Ticket storage tkt = tickets[tokenId];

        if (tkt.checkedIn) revert YouHaveAlreadyCheckedIn();

        bytes32 hash = keccak256(
            abi.encodePacked(address(this), block.chainid, tokenId, ownerAddr, tkt.eventId, nonce, expiration)
        );

        address signer = hash.toEthSignedMessageHash().recover(signature);
        if (signer != ownerAddr) revert InvalidSigner();

        usedNonces[nonce] = true;

        tkt.checkedIn = true;

        emit TicketCheckedIn(tokenId, tkt.eventId);
    }

    // This function syncs offline check-ins that were done during network downtime
    function syncOfflineCheckIns(uint256 eventId, uint256[] calldata tokenIds) external whenNotPaused {
        if (eventId == 0 || eventId >= s_nextEventId) revert InvalidEvent();

        Event storage ev = events[eventId];
        uint256 checkInStart = ev.startTime - 10 hours;
        if (block.timestamp < checkInStart) revert EventHasNotStarted();

        if (msg.sender != ev.organizer && !s_checkInManagers[ev.organizer][msg.sender]) revert InvalidSigner();

        for (uint256 i = 0; i < tokenIds.length; i++) {
            uint256 tid = tokenIds[i];

            if (tid == 0 || tid >= s_nextTokenId) revert InvalidTicket();

            Ticket storage tkt = tickets[tid];

            if (tkt.eventId != eventId) revert InvalidTicket();

            if (!tkt.checkedIn) {
                tkt.checkedIn = true;
                emit TicketCheckedIn(tid, eventId);
            }
        }
    }

    // This function allows an organizer to appoint a user as their check in manager
    function setCheckInManager(address manager, bool status) external {
        if (manager == address(0)) revert InvalidSigner();
        s_checkInManagers[msg.sender][manager] = status;
        emit CheckInManagerUpdated(msg.sender, manager, status);
    }

    // This function allows an Organizer to withdraw their balance from ticket sales
    function withdrawOrganizerFunds() external nonReentrant {
        uint256 amount = s_organizerBalance[msg.sender];
        if (amount == 0) revert InsufficientFunds();

        s_organizerBalance[msg.sender] = 0;

        (bool success,) = payable(msg.sender).call{value: amount}("");
        if (!success) revert WithdrawFailed();

        emit Withdrawal(msg.sender, amount);
    }

    // This function allows withdrawal of Fees from the contract
    // This function can only be called by the contract owner
    function withdrawFees() external onlyOwner nonReentrant {
        if (s_feesBalance == 0) revert InsufficientFunds();

        (bool success,) = payable(msg.sender).call{value: s_feesBalance}("");
        if (!success) revert WithdrawFailed();

        emit Withdrawal(msg.sender, s_feesBalance);
        s_feesBalance = 0;
    }

    // This function can be used by the contract owner to set contract ticket fees.
    function setFees(uint256 _ticketFee) external onlyOwner nonReentrant {
        if (_ticketFee > 20) revert FeeExceedsLimit();
        s_ticketFee = _ticketFee;
    }

    // This Function sets a new AI Signer address
    function setAiSigner(address newSigner) external onlyOwner {
        if (newSigner == address(0)) revert InvalidSigner();
        aiSigner = newSigner;
        emit AiSignerUpdated(newSigner);
    }

    function updateMerkleRoot(uint256 eventId, bytes32 root) external {
        if (eventId == 0 || eventId >= s_nextEventId) revert InvalidEvent();
        if (events[eventId].organizer != msg.sender && msg.sender != owner()) revert MustBeEventOrganizer();
        events[eventId].merkleRoot = root;
        emit MerkleRootUpdated(eventId, root);
    }

    // This Function updates the metadata of a ticket
    function updateTicketMetadata(uint256 tokenId, string calldata newCid) external {
        if (tokenId == 0 || tokenId >= s_nextTokenId) revert InvalidTicket();
        if (msg.sender != aiSigner && msg.sender != owner()) revert InvalidSigner();
        tickets[tokenId].metadataCid = newCid;
        emit MetadataUpdated(tokenId, newCid);
    }

    /////////////////////////////////////
    /////     Public Functions     /////
    ///////////////////////////////////
    function _update(address to, uint256 tokenId, address auth) internal override returns (address) {
        address from = _ownerOf(tokenId);

        if (from != address(0) && to != address(0)) {
            revert TicketIsSoulBound();
        }

        return super._update(to, tokenId, auth);
    }

    ///////////////////////////////////////
    /////     Internal Functions     /////
    /////////////////////////////////////
    function _verifyMerkle(bytes32 leaf, bytes32[] calldata proof, bytes32 root) internal pure returns (bool) {
        bytes32 computed = leaf;
        for (uint256 i = 0; i < proof.length; i++) {
            bytes32 el = proof[i];
            computed =
                computed <= el ? keccak256(abi.encodePacked(computed, el)) : keccak256(abi.encodePacked(el, computed));
        }
        return computed == root;
    }

    ////////////////////////////////////////////////////
    /////    Public & External View Functions     /////
    //////////////////////////////////////////////////
    // This function returns the total number of events that have been created
    function totalEvents() external view returns (uint256) {
        return s_nextEventId - 1;
    }

    // This Function returns the total tickets the contract has sold
    function totalTicketsSold() external view returns (uint256) {
        return s_totalTicketsSold;
    }

    // This function gets all the event tickets a user has
    function getUserTicketIds(address user) external view returns (uint256[] memory) {
        return s_userTickets[user];
    }

    // This function gets all events by an organizer
    function getOrganizerEvents(address organizer) external view returns (uint256[] memory) {
        return s_organizerEvents[organizer];
    }

    // This returns the withdrawable balance of the organizer
    function getOrganizerBalance(address organizer) external view returns (uint256) {
        return s_organizerBalance[organizer];
    }

    // This function checks if a user is a check in manager of an organizer
    function isCheckInManager(address organizer, address manager) external view returns (bool) {
        return s_checkInManagers[organizer][manager];
    }

    function tokenURI(uint256 tokenId) public view override returns (string memory) {
        if (tokenId == 0 || tokenId >= s_nextTokenId) revert InvalidTicket();
        if (_ownerOf(tokenId) == address(0)) revert InvalidTicket();
        return string(
            abi.encodePacked("https://indexer-storage-testnet-standard.0g.ai/file/", tickets[tokenId].metadataCid)
        );
    }
}
