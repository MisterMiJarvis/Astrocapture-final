import { AstronomyData } from '../types';

const API_URL = '/api/astronomy';

// Helper to format date as YYYY-MM-DD
const formatDateForApi = (date: Date): string => {
    return date.toISOString().split('T')[0];
};

export const fetchAstronomyData = async (latitude: number, longitude: number, date: Date): Promise<AstronomyData> => {
    const params = new URLSearchParams({ lat: String(latitude), lon: String(longitude), date: formatDateForApi(date) });
    const url = `${API_URL}?${params.toString()}`;

    try {
        const response = await fetch(url);
        if (!response.ok) {
            const errorData = await response.json();
            throw new Error(`Astronomy API Error: ${errorData.message || response.statusText}`);
        }
        const data = await response.json();
        
        // The API returns an object that matches our needs.
        // We'll return it directly and assert its type for use in the component.
        return data as AstronomyData;

    } catch (error) {
        console.error("Failed to fetch astronomy data:", error);
        throw error; // Re-throw to be handled by the component.
    }
};
