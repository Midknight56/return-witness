private let byteUnits: [(unit: String, size: Int)] = [
  ("KB", 1_000), ("MB", 1_000_000), ("GB", 1_000_000_000), ("TB", 1_000_000_000_000),
]

/// Decimal units, rounded half up. The bytes closure supplies the localized word from the string table.
public func bytesText(_ n: Int, bytes: (Int) -> String) -> String {
  guard n >= byteUnits[0].size else { return bytes(n) }
  for (index, entry) in byteUnits.enumerated() {
    var scale = entry.unit == "KB" ? 1 : 10
    var rounded = scaledBytes(n, size: entry.size, scale: scale)
    if entry.unit == "MB", rounded >= 100 {
      scale = 1
      rounded = scaledBytes(n, size: entry.size, scale: scale)
    }
    if rounded >= 1_000 * scale, index < byteUnits.count - 1 { continue }
    let value = scale == 1 ? String(rounded) : "\(rounded / 10).\(rounded % 10)"
    return "\(value) \(entry.unit)"
  }
  return bytes(n)
}

private func scaledBytes(_ n: Int, size: Int, scale: Int) -> Int {
  // Scale the remainder separately so large byte counts cannot overflow.
  let (whole, remainder) = n.quotientAndRemainder(dividingBy: size)
  return whole * scale + (remainder * scale + size / 2) / size
}
