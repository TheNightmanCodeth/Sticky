//
//  CircularJarLidBasic.swift
//  Sticky
//
//  Created by Joe Diragi on 12/25/25.
//

import SwiftUI

struct CircularJarLidBasic: View {
  let title: String
  let subtitle: String
  let date: String
  let size: CGFloat

  var body: some View {
    Circle()
      .fill(.white)
      .frame(width: size, height: size)
      .overlay {
        Circle()
          .stroke(.black, lineWidth: 3)
          .frame(width: size - 30, height: size - 30)
      }
      .overlay {
        template
      }
      .foregroundStyle(.black)
      .padding(.leading, 3)
      .padding(.top, 10)
      .background(.white)
  }

  var template: some View {
    VStack {
      Spacer()
      VStack(spacing: 10) {
        Text(title)
          .lineLimit(3)
          .allowsTightening(true)
          .minimumScaleFactor(0.4)
          .font(.title.pointSize(48))
          .fontWeight(.heavy)
          .padding(.horizontal, 50)

        Divider()
          .frame(width: size / 2)

        Text(subtitle)
          .font(.title2.pointSize(24))
          .fontWeight(.medium)
      }

      Spacer()
    }
    .frame(width: size, height: size)
    .overlay(alignment: .bottom) {
      Text(date)
        .font(.title3.pointSize(16))
        .padding(.bottom, size / 5.5)
    }
    .clipShape(Circle().inset(by: 10))
  }
}

#Preview {
  CircularJarLidBasic(title: "Nightcap", subtitle: "Peterson", date: "11/2025", size: 384)
    .padding(150)

}
