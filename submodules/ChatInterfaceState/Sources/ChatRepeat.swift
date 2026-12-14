import AccountContext
import TelegramCore

public extension ChatInterfaceState {
    /// Stage a repeat for the normal Send button. Never turn a draft into a comment on a forward.
    func withStagedRepeat(_ sourceIds: [EngineMessage.Id], in peerId: EnginePeer.Id) -> ChatInterfaceState? {
        guard self.composeInputState.isEmpty, self.mediaDraftState == nil,
              self.editMessage == nil, self.replyMessageSubject == nil,
              self.forwardMessageIds == nil, self.selectionState == nil,
              self.postSuggestionState == nil, self.sendMessageEffect == nil,
              !sourceIds.isEmpty, sourceIds.allSatisfy({ $0.peerId == peerId && $0.namespace == Namespaces.Message.Cloud }) else {
            return nil
        }
        let options = ChatInterfaceForwardOptionsState(hideNames: false, hideCaptions: false, unhideNamesOnCaptionChange: false)
        return self.withUpdatedForwardMessageIds(Set(sourceIds).sorted()).withUpdatedForwardOptionsState(options)
    }
}
