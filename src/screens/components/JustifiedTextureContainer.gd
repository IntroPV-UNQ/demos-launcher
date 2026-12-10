tool
class_name OptimalTextureContainer
extends Container

export(float, 0.0, 64.0) var h_separation = 8.0 setget set_h_separation
export(float, 0.0, 64.0) var v_separation = 8.0 setget set_v_separation
export(bool) var allow_vertical_flow = true setget set_allow_vertical_flow


func set_h_separation(value):
	h_separation = max(0.0, value)
	queue_sort()


func set_v_separation(value):
	v_separation = max(0.0, value)
	queue_sort()


func set_allow_vertical_flow(value):
	allow_vertical_flow = value
	queue_sort()


func _notification(what):
	if what == NOTIFICATION_SORT_CHILDREN:
		_sort_children()
	elif what == NOTIFICATION_CHILD_ORDER_CHANGED:
		queue_sort()


func _sort_children():
	var items = []
	for child in get_children():
		if not (child is TextureRect) or not child.visible:
			continue
		if child.texture == null:
			continue

		var tex_size = child.texture.get_size()
		if tex_size.x <= 0.0 or tex_size.y <= 0.0:
			continue

		if not child.expand:
			child.expand = true
		if child.stretch_mode != TextureRect.STRETCH_KEEP_ASPECT_CENTERED:
			child.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED

		var aspect = max(0.001, tex_size.x / tex_size.y)
		items.append({ "node": child, "aspect": aspect })

	var n = items.size()
	if n == 0 or rect_size.x <= 0.0 or rect_size.y <= 0.0:
		return

	if n == 1:
		var aspect = items[0]["aspect"]
		var target_w = rect_size.x
		var target_h = target_w / aspect
		if target_h > rect_size.y:
			target_h = rect_size.y
			target_w = target_h * aspect

		var pos = (rect_size - Vector2(target_w, target_h)) * 0.5
		fit_child_in_rect(items[0]["node"], Rect2(pos, Vector2(target_w, target_h)))
		return

	var best_layout = null
	var best_score = -1.0

	for row_count in range(1, n + 1):
		var candidate = _solve_horizontal(items, row_count)
		if candidate != null and candidate["score"] > best_score:
			best_score = candidate["score"]
			best_layout = candidate

	if allow_vertical_flow:
		for col_count in range(1, n + 1):
			var candidate = _solve_vertical(items, col_count)
			if candidate != null and candidate["score"] > best_score:
				best_score = candidate["score"]
				best_layout = candidate

	if best_layout != null:
		_apply_layout(best_layout)


func _solve_horizontal(items, k):
	var aspects = []
	for item in items:
		aspects.append(item["aspect"])

	var partitions = _partition_balanced(aspects, k)
	if partitions.empty():
		return null

	var rows = []
	var total_height = 0.0

	for part in partitions:
		var start_idx = part[0]
		var end_idx = part[1]
		var count = end_idx - start_idx
		var aspect_sum = 0.0
		for i in range(start_idx, end_idx):
			aspect_sum += aspects[i]

		var avail_w = max(1.0, rect_size.x - h_separation * max(0, count - 1))
		var row_h = avail_w / max(0.001, aspect_sum)
		total_height += row_h
		rows.append({
			"start": start_idx,
			"end": end_idx,
			"height": row_h,
			"aspect_sum": aspect_sum
		})

	total_height += v_separation * max(0, k - 1)

	var scale_factor = 1.0
	if total_height > rect_size.y:
		scale_factor = rect_size.y / total_height

	var used_area = 0.0
	var rects = []
	var y_cursor = (rect_size.y - total_height * scale_factor) * 0.5

	for r in rows:
		var row_h = r["height"] * scale_factor
		var count = r["end"] - r["start"]
		var scaled_h_sep = h_separation * scale_factor
		var row_w = (r["aspect_sum"] * row_h) + scaled_h_sep * max(0, count - 1)
		var x_cursor = (rect_size.x - row_w) * 0.5

		for i in range(r["start"], r["end"]):
			var item_w = row_h * aspects[i]
			rects.append({
				"node": items[i]["node"],
				"rect": Rect2(x_cursor, y_cursor, item_w, row_h)
			})
			used_area += item_w * row_h
			x_cursor += item_w + scaled_h_sep

		y_cursor += row_h + v_separation * scale_factor

	return { "score": used_area, "rects": rects }


func _solve_vertical(items, k):
	var inv_aspects = []
	for item in items:
		inv_aspects.append(1.0 / max(0.001, item["aspect"]))

	var partitions = _partition_balanced(inv_aspects, k)
	if partitions.empty():
		return null

	var cols = []
	var total_width = 0.0

	for part in partitions:
		var start_idx = part[0]
		var end_idx = part[1]
		var count = end_idx - start_idx
		var inv_sum = 0.0
		for i in range(start_idx, end_idx):
			inv_sum += inv_aspects[i]

		var avail_h = max(1.0, rect_size.y - v_separation * max(0, count - 1))
		var col_w = avail_h / max(0.001, inv_sum)
		total_width += col_w
		cols.append({
			"start": start_idx,
			"end": end_idx,
			"width": col_w,
			"inv_sum": inv_sum
		})

	total_width += h_separation * max(0, k - 1)

	var scale_factor = 1.0
	if total_width > rect_size.x:
		scale_factor = rect_size.x / total_width

	var used_area = 0.0
	var rects = []
	var x_cursor = (rect_size.x - total_width * scale_factor) * 0.5

	for c in cols:
		var col_w = c["width"] * scale_factor
		var count = c["end"] - c["start"]
		var scaled_v_sep = v_separation * scale_factor
		var col_h = (c["inv_sum"] * col_w) + scaled_v_sep * max(0, count - 1)
		var y_cursor = (rect_size.y - col_h) * 0.5

		for i in range(c["start"], c["end"]):
			var item_h = col_w * inv_aspects[i]
			rects.append({
				"node": items[i]["node"],
				"rect": Rect2(x_cursor, y_cursor, col_w, item_h)
			})
			used_area += col_w * item_h
			y_cursor += item_h + scaled_v_sep

		x_cursor += col_w + h_separation * scale_factor

	return { "score": used_area, "rects": rects }


func _partition_balanced(weights, k):
	var n = weights.size()
	if k <= 0 or k > n:
		return []

	var prefix = [0.0]
	for w in weights:
		prefix.append(prefix.back() + w)

	var dp = []
	var divider = []
	for i in range(n + 1):
		var row_dp = []
		var row_div = []
		for j in range(k + 1):
			row_dp.append(INF)
			row_div.append(0)
		dp.append(row_dp)
		divider.append(row_div)

	for i in range(1, n + 1):
		dp[i][1] = prefix[i]
	for j in range(1, k + 1):
		dp[1][j] = weights[0]

	for i in range(2, n + 1):
		for j in range(2, k + 1):
			for x in range(1, i):
				var cost = max(dp[x][j - 1], prefix[i] - prefix[x])
				if cost < dp[i][j]:
					dp[i][j] = cost
					divider[i][j] = x

	var result = []
	var curr_n = n
	var curr_k = k
	while curr_k > 1:
		var split = divider[curr_n][curr_k]
		result.push_front([split, curr_n])
		curr_n = split
		curr_k -= 1
	result.push_front([0, curr_n])

	return result


func _apply_layout(layout):
	for entry in layout["rects"]:
		fit_child_in_rect(entry["node"], entry["rect"])
