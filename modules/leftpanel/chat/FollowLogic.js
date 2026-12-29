const AWAY_PX = 1;

function afterStep(follow, step, motion) {
    if (!step.user || step.direction === 0) {
        motion.away = 0;
        return follow;
    }
    const towardEnd = step.flickVelocity ? step.flickVelocity > 0 : step.direction < 0;
    if (towardEnd) {
        motion.away = 0;
        return follow || (step.rise < 0 && step.atEnd && step.gap >= 0 && step.gap < 1);
    }
    if (step.gap <= 0 || step.rise < 0)
        motion.away = 0;
    else
        motion.away += step.rise;
    return follow && motion.away < AWAY_PX;
}

function mayPin(follow, userMoving) {
    return follow && !userMoving;
}

if (typeof module !== "undefined")
    module.exports = { afterStep, mayPin };
