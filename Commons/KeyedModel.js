.pragma library

// Brings a ListModel in step with `rows` (plain objects carrying `keyRole`)
// by updating, moving, inserting and removing rows in place — never clear()
// and refill — so a view's Ui/RowMotion transitions see survivors move and
// newcomers arrive, and the scroll position survives the change.
//
// Surviving rows take their new roles first: a row whose height changes must
// do so before a remove/insert starts a displaced transition, or the next row
// parks over it at the stale target. Duplicate keys are allowed; they pair up
// in order.
function sync(model, rows, keyRole) {
    var wanted = ({});
    for (var w = 0; w < rows.length; w++) {
        var k = rows[w][keyRole];
        (wanted[k] = wanted[k] || []).push(rows[w]);
    }

    // Survivors take their roles, and rows no longer wanted go.
    var used = ({});
    for (var r = 0; r < model.count; r++) {
        var key = model.get(r)[keyRole];
        var n = used[key] || 0;
        var list = wanted[key];
        if (list && n < list.length) {
            used[key] = n + 1;
            model.set(r, list[n]);
        }
    }
    used = ({});
    var keep = [];
    for (var c = 0; c < model.count; c++) {
        var ck = model.get(c)[keyRole];
        var cn = used[ck] || 0;
        keep.push(!!wanted[ck] && cn < wanted[ck].length);
        if (keep[c])
            used[ck] = cn + 1;
    }
    for (var d = model.count - 1; d >= 0; d--) {
        if (!keep[d])
            model.remove(d, 1);
    }

    // Then into order: move a survivor up, or insert a newcomer. `pending`
    // counts the survivors not yet placed, so a newcomer (the common case
    // while a filter widens) is inserted without scanning the rest.
    var pending = used;
    for (var i = 0; i < rows.length; i++) {
        var want = rows[i][keyRole];
        if (i < model.count && model.get(i)[keyRole] === want) {
            if (pending[want])
                pending[want] -= 1;
            continue;
        }
        var from = -1;
        for (var j = i + 1; pending[want] > 0 && j < model.count; j++) {
            if (model.get(j)[keyRole] === want) {
                from = j;
                break;
            }
        }
        if (from >= 0) {
            pending[want] -= 1;
            model.move(from, i, 1);
            model.set(i, rows[i]);
        } else {
            model.insert(i, rows[i]);
        }
    }
    if (model.count > rows.length)
        model.remove(rows.length, model.count - rows.length);
}
