import '../models/outing_models.dart';

/// Local preview dummy data used when `/api/outings` is not yet live or unreachable.
class OutingDummyData {
  OutingDummyData._();

  static const List<OutingPlaceModel> sampleOutings = [
    OutingPlaceModel(
      id: 'demo-outing-1',
      name: 'Ghogha Beach Sunset Point',
      category: 'Beaches',
      kind: 'place',
      shortDescription:
          'Quiet coastline ideal for golden-hour walks, sea breeze & photography.',
      description:
          'Located just a short drive from Bhavnagar city, Ghogha Beach offers wide open horizons, calm evening winds, and stunning golden sunsets — a favourite spot for photography walks and weekend group hangouts.',
      city: 'Bhavnagar',
      area: 'Ghogha',
      address: 'Ghogha Coastline, Bhavnagar District, Gujarat',
      latitude: 21.6822,
      longitude: 72.2756,
      coverImageUrl:
          'https://images.unsplash.com/photo-1507525428034-b723cf961d3e?w=900&q=80',
      galleryUrls: [
        'https://images.unsplash.com/photo-1506744038136-46273834b3fb?w=900&q=80',
      ],
      thingsToDo: [
        'Sunset Photography',
        'Beach Walk',
        'Acoustic Jamming',
        'Group Hangouts',
      ],
      facilities: ['Open Parking', 'Tea Stalls Nearby', 'Scenic Viewpoint'],
      bestTimeToVisit: '5:00 PM – 7:15 PM',
      rating: 4.7,
      reviewCount: 164,
      distanceKm: 18.0,
      upcomingActivityCount: 2,
    ),
    OutingPlaceModel(
      id: 'demo-outing-2',
      name: 'Victoria Park Nature Trail',
      category: 'Parks',
      kind: 'place',
      shortDescription:
          'Lush urban forest reserve perfect for morning runs, cycling & birdwatching.',
      description:
          'One of the oldest green reserves in Gujarat, Victoria Park is packed with shaded walking loops, deer habitats, peaceful ponds, and fresh air every morning.',
      city: 'Bhavnagar',
      area: 'Victoria Park Road',
      address: 'Victoria Park, Kaliyabid, Bhavnagar 364002',
      latitude: 21.7418,
      longitude: 72.1445,
      coverImageUrl:
          'https://images.unsplash.com/photo-1441974231531-c6227db76b6e?w=900&q=80',
      thingsToDo: [
        'Morning Running',
        'Nature Photography',
        'Birdwatching',
        'Cycling Loop',
      ],
      facilities: ['Walking Track', 'Parking', 'Drinking Water', 'Restrooms'],
      bestTimeToVisit: '6:00 AM – 8:30 AM',
      rating: 4.8,
      reviewCount: 312,
      distanceKm: 2.8,
      upcomingActivityCount: 3,
    ),
    OutingPlaceModel(
      id: 'demo-outing-3',
      name: 'Bortalav (Gaurishankar) Lake',
      category: 'Lakes',
      kind: 'place',
      shortDescription:
          'Scenic lakeside promenade popular for sunset strolls & casual meetups.',
      description:
          'Spread across a tranquil stretch in western Bhavnagar, Bortalav Lake features wide breezy paths, shimmering evening reflections, and plenty of room for group conversations and cycling.',
      city: 'Bhavnagar',
      area: 'Bortalav',
      address: 'Gaurishankar Lake Road, Bhavnagar 364003',
      latitude: 21.7510,
      longitude: 72.1170,
      coverImageUrl:
          'https://images.unsplash.com/photo-1439066615861-d1af74d74000?w=900&q=80',
      thingsToDo: [
        'Evening Walk',
        'Lake Photography',
        'Cycling',
        'Picnic & Hangout',
      ],
      facilities: ['Promenade', 'Seating Benches', 'Food Carts', 'Parking'],
      bestTimeToVisit: '5:30 PM – 7:30 PM',
      rating: 4.6,
      reviewCount: 198,
      distanceKm: 4.2,
      upcomingActivityCount: 1,
    ),
    OutingPlaceModel(
      id: 'demo-outing-4',
      name: 'Takhteshwar Hilltop Sunset Jam',
      category: 'Music & Jam',
      kind: 'activity',
      shortDescription:
          'Unplugged weekend singing & acoustic guitar sessions overlooking the city.',
      description:
          'Bring your guitar, ukulele, cajón or just your love for music! Local singers, musicians and listeners gather every weekend evening near the breezy hilltop steps.',
      city: 'Bhavnagar',
      area: 'Takhteshwar',
      address: 'Takhteshwar Hill Viewpoint, Bhavnagar 364001',
      latitude: 21.7568,
      longitude: 72.1449,
      coverImageUrl:
          'https://images.unsplash.com/photo-1511671782779-c97d3d27a1d4?w=900&q=80',
      thingsToDo: [
        'Live Acoustic Jam',
        'Group Singing',
        'City Panorama Views',
        'Meet Local Creators',
      ],
      facilities: ['Open Amphitheatre Steps', 'City Viewpoint', 'Nearby Cafés'],
      bestTimeToVisit: '6:00 PM – 8:30 PM',
      rating: 4.9,
      reviewCount: 87,
      distanceKm: 1.5,
      upcomingActivityCount: 2,
    ),
    OutingPlaceModel(
      id: 'demo-outing-5',
      name: 'Weekend Photography Walk',
      category: 'Photography',
      kind: 'activity',
      shortDescription:
          'Guided golden-hour street & heritage architecture photo walk.',
      description:
          'Open to smartphone and DSLR photographers alike. Explore classic arches, vibrant morning markets, and warm golden light with fellow TOLII creators.',
      city: 'Bhavnagar',
      area: 'Nilambag',
      address: 'Nilambag Circle Heritage Route, Bhavnagar 364002',
      latitude: 21.7712,
      longitude: 72.1394,
      coverImageUrl:
          'https://images.unsplash.com/photo-1516035069371-29a1b244cc32?w=900&q=80',
      thingsToDo: [
        'Street Photography',
        'Composition Tips',
        'Coffee Debrief After',
      ],
      facilities: ['Guided Route', 'Beginner Friendly'],
      bestTimeToVisit: '6:30 AM – 9:00 AM',
      rating: 4.7,
      reviewCount: 54,
      distanceKm: 2.0,
      upcomingActivityCount: 1,
    ),
  ];

  static List<OutingPlaceModel> filter({
    String category = 'All',
    String filter = 'all',
    String search = '',
  }) {
    final q = search.trim().toLowerCase();
    var list = sampleOutings.where((o) {
      final matchesCategory = category == 'All' ||
          o.category.toLowerCase() == category.toLowerCase();
      final matchesSearch = q.isEmpty ||
          o.name.toLowerCase().contains(q) ||
          o.area.toLowerCase().contains(q) ||
          o.category.toLowerCase().contains(q) ||
          o.shortDescription.toLowerCase().contains(q);
      final matchesQuick = switch (filter) {
        'places' => o.kind == 'place',
        'activities' => o.kind == 'activity',
        _ => true,
      };
      return matchesCategory && matchesSearch && matchesQuick;
    }).toList();

    if (filter == 'top_rated') {
      list.sort((a, b) => b.rating.compareTo(a.rating));
    } else if (filter == 'nearby') {
      list.sort((a, b) => (a.distanceKm ?? 99).compareTo(b.distanceKm ?? 99));
    } else if (filter == 'popular') {
      list.sort((a, b) => b.reviewCount.compareTo(a.reviewCount));
    }
    return list;
  }
}
