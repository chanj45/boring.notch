//
//  TabButton.swift
//  boringNotch
//
//  Created by Hugo Persson on 2024-08-24.
//

import SwiftUI

struct TabButton: View {
    let label: String
    let icon: String
    let selected: Bool
    var showsBadge: Bool = false
    let onClick: () -> Void
    var onBadgeClick: (() -> Void)?
    
    var body: some View {
        ZStack(alignment: .topTrailing) {
            Button(action: onClick) {
                Image(systemName: icon)
                    .font(.system(size: 12, weight: .semibold))
                    .frame(width: 30, height: 26)
                    .contentShape(Capsule())
            }
            .buttonStyle(PlainButtonStyle())
            .help(label)

            if showsBadge {
                Button {
                    (onBadgeClick ?? onClick)()
                } label: {
                    Circle()
                        .fill(Color.red)
                        .frame(width: 7, height: 7)
                        .overlay {
                            Circle()
                                .strokeBorder(Color.black, lineWidth: 1.5)
                        }
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .help("Open latest \(label) activity")
                .offset(x: -1, y: 2)
            }
        }
        .frame(width: 30, height: 26)
    }
}

#Preview {
    TabButton(label: "Home", icon: "tray.fill", selected: true) {
        print("Tapped")
    }
}
