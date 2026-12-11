import Foundation
import SwiftUI

struct Calculator {
    private(set) var display = "0"
    private(set) var expression = ""
    private var stored: Double?
    private var operation: String?
    private var newEntry = true
    private var lastOperation: String?
    private var lastOperand: Double?

    private var value: Double { Double(display) ?? 0 }
    private func formatted(_ number: Double) -> String {
        guard number.isFinite else { return "Помилка" }
        if number == 0 { return "0" }
        return String(format: "%.12g", locale: Locale(identifier: "en_US_POSIX"), number)
    }
    private func calculate(_ a: Double, _ op: String, _ b: Double) -> Double {
        switch op {
        case "+": return a + b
        case "−": return a - b
        case "×": return a * b
        case "÷": return b == 0 ? .nan : a / b
        default: return b
        }
    }
    mutating func press(_ key: String) {
        if key == "AC" { self = Calculator(); return }
        if display == "Помилка" { self = Calculator() }
        if key == "," || (key.count == 1 && key.first?.isNumber == true) {
            if newEntry {
                if operation == nil { expression = ""; lastOperation = nil; lastOperand = nil }
                display = "0"; newEntry = false
            }
            if key == "," {
                if !display.contains(".") { display += "." }
            } else if display.filter({ $0.isNumber }).count < 12 {
                if display == "0" { display = key } else { display += key }
            }
            return
        }
        switch key {
        case "+/−":
            if value != 0 {
                display = display.hasPrefix("-") ? String(display.dropFirst()) : "-" + display
            }
            if operation != nil { newEntry = false }
        case "%":
            let amount = value
            if let op = operation, let base = stored, op == "+" || op == "−" {
                display = formatted(base * amount / 100)
            } else { display = formatted(amount / 100) }
            if operation != nil { newEntry = false }
        case "+", "−", "×", "÷":
            if let a = stored, let op = operation, !newEntry {
                display = formatted(calculate(a, op, value))
            }
            if display == "Помилка" {
                stored = nil; operation = nil; expression = ""; newEntry = true; return
            }
            stored = value; operation = key; newEntry = true
            expression = "\(display) \(key)"
            lastOperation = nil; lastOperand = nil
        case "=":
            if let a = stored, let op = operation {
                let b = value
                expression = "\(formatted(a)) \(op) \(formatted(b)) ="
                display = formatted(calculate(a, op, b))
                stored = nil; operation = nil; newEntry = true
                lastOperation = op; lastOperand = b
            } else if let op = lastOperation, let b = lastOperand {
                let a = value
                expression = "\(formatted(a)) \(op) \(formatted(b)) ="
                display = formatted(calculate(a, op, b)); newEntry = true
            }
        default: break
        }
    }
}
@main
struct MyCalculatorApp: App {
    var body: some Scene { WindowGroup { CalculatorView() } }
}
struct CalculatorView: View {
    @State private var calculator = Calculator()
    private let rows = [["AC", "+/−", "%", "÷"], ["7", "8", "9", "×"],
                        ["4", "5", "6", "−"], ["1", "2", "3", "+"], ["0", ",", "="]]
    private let orange = Color(red: 0.94, green: 0.55, blue: 0.06)
    var body: some View {
        GeometryReader { geometry in
            let width = max(1, min(geometry.size.width - 32, 460))
            let keyWidth = max(1, (width - 30) / 4)
            let keyHeight = max(38, min(82, (geometry.size.height - 132) / 5 - 10))
            VStack(spacing: 10) {
                HStack {
                    Text("My Calculator").font(.subheadline.weight(.medium))
                    Spacer()
                    Image(systemName: "calculator")
                }.foregroundStyle(.secondary)
                Spacer(minLength: 4)
                VStack(alignment: .trailing, spacing: 6) {
                    Text(calculator.expression.replacingOccurrences(of: ".", with: ","))
                        .font(.title3).foregroundStyle(.secondary)
                        .lineLimit(1).minimumScaleFactor(0.5)
                    Text(calculator.display.replacingOccurrences(of: ".", with: ","))
                        .font(.system(size: 64, weight: .light, design: .rounded))
                        .monospacedDigit().lineLimit(1).minimumScaleFactor(0.32)
                        .accessibilityLabel("Результат: \(calculator.display)")
                }.frame(maxWidth: .infinity, alignment: .trailing).padding(.bottom, 8)
                ForEach(rows, id: \.self) { row in
                    HStack(spacing: 10) {
                        ForEach(row, id: \.self) { key in
                            Button { calculator.press(key) } label: {
                                Text(key)
                                    .font(.system(size: 29, weight: .medium, design: .rounded))
                                    .frame(width: key == "0" ? keyWidth * 2 + 10 : keyWidth, height: keyHeight)
                                    .background(keyColor(key), in: RoundedRectangle(cornerRadius: 20))
                                    .foregroundStyle(.white)
                            }.buttonStyle(.plain)
                        }
                    }
                }
            }.frame(width: width)
             .frame(maxWidth: .infinity, maxHeight: .infinity)
             .padding(.vertical, 8)
        }.background(Color(red: 0.055, green: 0.055, blue: 0.065).ignoresSafeArea())
         .preferredColorScheme(.dark)
    }
    private func keyColor(_ key: String) -> Color {
        if ["÷", "×", "−", "+", "="].contains(key) { return orange }
        if ["AC", "+/−", "%"].contains(key) { return Color(white: 0.33) }
        return Color(white: 0.16)
    }
}
