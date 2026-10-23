extends RefCounted
## Combined depot objective. Release is deliberately not an input: escort arrival is.
static func complete(handled: int,total: int,evacuated: int,hostages: int,evidence: int,need: int,inside: bool) -> bool:
    return total>0 and hostages>0 and need>0 and handled>=total and evacuated>=hostages and evidence>=need and inside

## Initial design thresholds, NOT measured player pacing. Isolated evaluation only.
static func grade(won: bool,elapsed: float,accuracy: float,damage: float,custody: int,total: int,violations: int) -> String:
    if not won:
        return "F"
    if violations==0 and total>0 and custody*2>=total:
        if elapsed<480 and accuracy>=.5 and damage<=25:
            return "S"
        if elapsed<660 and accuracy>=.32 and damage<=60:
            return "A"
    return "B" if elapsed<900 else "C"
