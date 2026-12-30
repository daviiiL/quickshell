const reserveShare = 0.6;

function cap(screenWidth) {
    return Math.floor(screenWidth * reserveShare);
}

function reserves(pinned, detached, screenWidth, minWidth) {
    return pinned && !detached && cap(screenWidth) >= minWidth;
}

function maxWidth(reserving, screenWidth, minWidth) {
    return reserving ? cap(screenWidth) : Math.max(minWidth, screenWidth);
}

function zone(reserving, shown, width) {
    return reserving && shown ? width : 0;
}

if (typeof module !== "undefined")
    module.exports = { cap, reserves, maxWidth, zone };
