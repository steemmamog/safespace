# Messaging

Chats, message requests and the live connection.

**Level:** 5

**May import:** every module on levels 0 to 4 (not content)

## Tables it owns

- Conversation
- ConversationParticipant
- Message
- MessageRequest

## Folders

- `public-interface/`: the only part other modules may import
- `http-endpoints/`: the URLs people call
- `business-rules/`: who may do what, and what happens
- `database-access/`: this module's SQL queries (private)
- `tests/`: tests for this module
- `live-connection/`: the WebSocket connection for live chat
- `scheduled-jobs/`: jobs that run on a timer
