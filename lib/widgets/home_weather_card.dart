import 'package:material_ui/material_ui.dart';

import '../services/resort_index.dart';
import '../services/weather_service.dart';
import '../theme/space_theme.dart';

class HomeWeatherCard extends StatelessWidget {
  const HomeWeatherCard({
    super.key,
    required this.resort,
    required this.weather,
    required this.onOpen,
    required this.onRetry,
  });

  final Resort resort;
  final Future<WeatherSnapshot>? weather;
  final VoidCallback onOpen;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Material(
    color: Colors.transparent,
    child: Ink(
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xD9233862), Color(0xC9141B32), Color(0xD90C1020)],
          stops: [0, 0.48, 1],
        ),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: SpacePalette.orange.withValues(alpha: 0.3)),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(24),
        onTap: onOpen,
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: FutureBuilder<WeatherSnapshot>(
            key: ValueKey(resort.id),
            future: weather,
            builder: (context, snapshot) {
              final current = snapshot.data;
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(
                        Icons.push_pin_outlined,
                        color: SpacePalette.orange,
                        size: 20,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          resort.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: SpacePalette.text,
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      const Icon(
                        Icons.chevron_right_rounded,
                        color: SpacePalette.orangeLight,
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'SAVED WEATHER · ${resort.country}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: SpacePalette.muted,
                      fontSize: 9,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.65,
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (snapshot.hasError)
                    Row(
                      children: [
                        const Expanded(
                          child: Text(
                            'Weather unavailable',
                            style: TextStyle(color: SpacePalette.text),
                          ),
                        ),
                        IconButton(
                          tooltip: 'Retry saved weather',
                          onPressed: onRetry,
                          icon: const Icon(
                            Icons.refresh,
                            color: SpacePalette.orange,
                          ),
                        ),
                      ],
                    )
                  else if (current == null)
                    const SizedBox(
                      width: 24,
                      height: 24,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: SpacePalette.orange,
                      ),
                    )
                  else
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                current.condition,
                                style: const TextStyle(
                                  color: SpacePalette.text,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                current.snowDepth == null
                                    ? 'Snow depth unavailable'
                                    : '${(current.snowDepth! * 100).round()} cm snow',
                                style: const TextStyle(
                                  color: SpacePalette.muted,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 10),
                        Text(
                          current.temperature == null
                              ? '—°'
                              : '${current.temperature!.round()}°',
                          style: const TextStyle(
                            color: SpacePalette.text,
                            fontSize: 34,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                ],
              );
            },
          ),
        ),
      ),
    ),
  );
}
