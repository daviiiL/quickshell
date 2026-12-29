.pragma library

function forwardTyping(event, receiver) {
    const code = event.text.length ? event.text.charCodeAt(0) : 0;
    if (code < 32 || code === 127 || (event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier)))
        return;
    receiver.typed(event.text);
    event.accepted = true;
}

function canPickModel(online, session) {
    return online && !!session && (!!session.sessionID || session.status === "draft");
}

function canRefreshModels(pending, visible, online) {
    return !pending && (!visible || online);
}

function canEdit(session, sessionID, message) {
    return !!session && session.sessionID === sessionID && message?.role === "user" && session.messages.includes(message);
}

function canOfferEdit(focused, visible, online, chatActive) {
    return focused && visible && online && chatActive;
}
