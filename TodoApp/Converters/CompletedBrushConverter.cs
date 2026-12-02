using Avalonia.Data.Converters;
using Avalonia.Media;
using System;
using System.Globalization;

namespace TodoApp.Converters;

public class CompletedBrushConverter : IValueConverter
{
    public object? Convert(object? value, Type targetType,
                            object? parameter, CultureInfo culture)
        => value is true ? Brushes.Gray : Brushes.White;

    public object? ConvertBack(object? value, Type targetType,
                               object? parameter, CultureInfo culture)
        => throw new NotImplementedException();
}