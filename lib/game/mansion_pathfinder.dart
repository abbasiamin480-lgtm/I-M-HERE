import 'dart:collection';
import 'dart:math';
import 'dart:ui' show Offset, Rect;

import 'mansion_layout.dart';

/// Grid-based A* pathfinder over [MansionLayout.allSolidWalls].
/// Ensures AI bots navigate cleanly through rooms and doorways without getting
/// stuck on walls or interior props.
class MansionPathfinder {
  MansionPathfinder._() {
    _buildStaticGrid();
  }

  static final MansionPathfinder instance = MansionPathfinder._();

  static const double cellSize = 40.0;
  static const int cols = 50; // 2000 / 40
  static const int rows = 35; // 1400 / 40
  static const double _clearanceRadius = 17.5;

  late final List<bool> _walkable;

  void _buildStaticGrid() {
    _walkable = List<bool>.filled(cols * rows, true);
    for (var r = 0; r < rows; r++) {
      for (var c = 0; c < cols; c++) {
        final center = cellCenter(c, r);
        final body = Rect.fromCircle(center: center, radius: _clearanceRadius);
        for (final wall in MansionLayout.allSolidWalls) {
          if (body.overlaps(wall)) {
            _walkable[r * cols + c] = false;
            break;
          }
        }
      }
    }
  }

  static Offset cellCenter(int c, int r) =>
      Offset(c * cellSize + cellSize * 0.5, r * cellSize + cellSize * 0.5);

  static (int, int) worldToCell(Offset pos) {
    final c = (pos.dx / cellSize).floor().clamp(0, cols - 1);
    final r = (pos.dy / cellSize).floor().clamp(0, rows - 1);
    return (c, r);
  }

  bool isCellWalkable(int c, int r) {
    if (c < 0 || c >= cols || r < 0 || r >= rows) return false;
    return _walkable[r * cols + c];
  }

  (int, int)? _nearestWalkableCell(int c, int r) {
    if (isCellWalkable(c, r)) return (c, r);
    final visited = <int>{r * cols + c};
    final queue = Queue<(int, int)>()..add((c, r));
    while (queue.isNotEmpty) {
      final (cx, cy) = queue.removeFirst();
      for (var dr = -1; dr <= 1; dr++) {
        for (var dc = -1; dc <= 1; dc++) {
          if (dc == 0 && dr == 0) continue;
          final nc = cx + dc;
          final nr = cy + dr;
          if (nc < 0 || nc >= cols || nr < 0 || nr >= rows) continue;
          final idx = nr * cols + nc;
          if (!visited.add(idx)) continue;
          if (_walkable[idx]) return (nc, nr);
          queue.add((nc, nr));
        }
      }
    }
    return null;
  }

  /// Computes a smoothed list of world waypoints from [start] to [goal].
  /// [closedDoors] are treated either as blocked (for Survivors when
  /// [avoidClosedDoors] is true) or as high-cost passable tiles (for Monster
  /// that smashes through them).
  List<Offset> findPath(
    Offset start,
    Offset goal, {
    List<Rect> closedDoors = const [],
    bool avoidClosedDoors = false,
  }) {
    final rawStart = worldToCell(start);
    final rawGoal = worldToCell(goal);
    final startCell = _nearestWalkableCell(rawStart.$1, rawStart.$2);
    final goalCell = _nearestWalkableCell(rawGoal.$1, rawGoal.$2);
    if (startCell == null || goalCell == null) return [goal];
    if (startCell == goalCell) return [goal];

    final doorBlocked = List<bool>.filled(cols * rows, false);
    if (closedDoors.isNotEmpty) {
      for (var r = 0; r < rows; r++) {
        for (var c = 0; c < cols; c++) {
          final idx = r * cols + c;
          if (!_walkable[idx]) continue;
          final center = cellCenter(c, r);
          final body = Rect.fromCircle(center: center, radius: 16.0);
          for (final door in closedDoors) {
            if (body.overlaps(door)) {
              doorBlocked[idx] = true;
              break;
            }
          }
        }
      }
    }

    final startIdx = startCell.$2 * cols + startCell.$1;
    final goalIdx = goalCell.$2 * cols + goalCell.$1;

    final gScore = List<double>.filled(cols * rows, double.infinity);
    final cameFrom = List<int>.filled(cols * rows, -1);
    final closed = List<bool>.filled(cols * rows, false);
    final open = _MinHeap();

    gScore[startIdx] = 0.0;
    open.push(startIdx, _heuristic(startCell.$1, startCell.$2, goalCell.$1, goalCell.$2));

    const dirs = [
      (1, 0, 1.0),
      (-1, 0, 1.0),
      (0, 1, 1.0),
      (0, -1, 1.0),
      (1, 1, 1.4142),
      (1, -1, 1.4142),
      (-1, 1, 1.4142),
      (-1, -1, 1.4142),
    ];

    var found = false;
    while (open.isNotEmpty) {
      final current = open.pop();
      if (current == goalIdx) {
        found = true;
        break;
      }
      if (closed[current]) continue;
      closed[current] = true;

      final cc = current % cols;
      final cr = current ~/ cols;

      for (final (dc, dr, baseStep) in dirs) {
        final nc = cc + dc;
        final nr = cr + dr;
        if (!isCellWalkable(nc, nr)) continue;

        // Disallow diagonal corner-cutting next to walls.
        if (dc != 0 && dr != 0) {
          if (!isCellWalkable(cc + dc, cr) || !isCellWalkable(cc, cr + dr)) {
            continue;
          }
        }

        final nIdx = nr * cols + nc;
        if (closed[nIdx]) continue;

        final hitsDoor = doorBlocked[nIdx];
        if (hitsDoor && avoidClosedDoors) continue;

        final stepCost = hitsDoor ? baseStep + 4.5 : baseStep;
        final tentativeG = gScore[current] + stepCost;
        if (tentativeG < gScore[nIdx]) {
          cameFrom[nIdx] = current;
          gScore[nIdx] = tentativeG;
          final f = tentativeG + _heuristic(nc, nr, goalCell.$1, goalCell.$2);
          open.push(nIdx, f);
        }
      }
    }

    if (!found) {
      // Fallback if closed doors completely sealed a Survivor route: retry ignoring doors.
      if (avoidClosedDoors && closedDoors.isNotEmpty) {
        return findPath(start, goal);
      }
      return [goal];
    }

    final cells = <Offset>[];
    var curr = goalIdx;
    while (curr != -1 && curr != startIdx) {
      cells.add(cellCenter(curr % cols, curr ~/ cols));
      curr = cameFrom[curr];
    }
    if (cells.isEmpty) return [goal];
    final waypoints = cells.reversed.toList();
    waypoints[waypoints.length - 1] = goal;
    return waypoints;
  }

  static double _heuristic(int c1, int r1, int c2, int r2) {
    final dx = (c1 - c2).abs();
    final dy = (r1 - r2).abs();
    return max(dx, dy) + 0.4142 * min(dx, dy);
  }
}

class _MinHeap {
  final List<(int, double)> _items = [];

  bool get isNotEmpty => _items.isNotEmpty;

  void push(int node, double priority) {
    _items.add((node, priority));
    var i = _items.length - 1;
    while (i > 0) {
      final parent = (i - 1) >> 1;
      if (_items[parent].$2 <= _items[i].$2) break;
      final tmp = _items[parent];
      _items[parent] = _items[i];
      _items[i] = tmp;
      i = parent;
    }
  }

  int pop() {
    final top = _items.first.$1;
    final last = _items.removeLast();
    if (_items.isNotEmpty) {
      _items[0] = last;
      var i = 0;
      while (true) {
        final left = (i << 1) + 1;
        final right = left + 1;
        var smallest = i;
        if (left < _items.length && _items[left].$2 < _items[smallest].$2) {
          smallest = left;
        }
        if (right < _items.length && _items[right].$2 < _items[smallest].$2) {
          smallest = right;
        }
        if (smallest == i) break;
        final tmp = _items[i];
        _items[i] = _items[smallest];
        _items[smallest] = tmp;
        i = smallest;
      }
    }
    return top;
  }
}
